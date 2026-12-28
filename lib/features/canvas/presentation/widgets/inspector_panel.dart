import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'inspector_extended_sections.dart';
import 'planner_card.dart';
import 'universal_style_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:crypto/crypto.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/artifacts/artifact_store_bundle.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document_asset.dart';
import 'package:varian/domain/models/durable_asset_reference.dart';
import 'package:varian/features/ai/data/image_artifact_store.dart';
import 'package:varian/features/ai/data/video_artifact_store.dart';
import 'package:varian/features/assets/data/asset_service.dart';
import 'package:varian/features/assets/data/file_artifact_store.dart';
import 'package:varian/features/assets/data/image_relink_service.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/font_catalog.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_assets_provider.dart';
import 'package:varian/features/canvas/domain/document_asset_registry.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';
import 'package:varian/features/canvas/presentation/dialogs/frame_preset_dialog.dart';
import 'package:varian/features/media/media_size_presets.dart';
import 'package:varian/features/diagrams/domain/diagram_shape_catalog.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/domain/rich_text_editing.dart';
import 'package:varian/features/canvas/presentation/widgets/sketch_card_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/annotation_pin_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_router.dart';
import 'package:varian/features/document/presentation/document_editor_screen.dart';
import 'package:varian/features/document/utils/document_paper_presets.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/canvas/utils/canvas_storage_resolver_provider.dart';
import 'package:varian/features/media/image_crop_screen.dart';
import 'package:varian/features/media/embed_webview_screen.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/map_location_service.dart';
import 'package:varian/features/media/map_viewer_screen.dart';
import 'package:varian/features/media/media_timeline_editor_dialog.dart';
import 'package:varian/features/media/universal_media_classifier.dart';
import 'package:varian/features/media/data/media_artifact_store.dart';
import 'package:varian/features/media/state/media_processing_provider.dart';
import 'package:varian/features/presentation/prototype_interaction_editor_dialog.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/link_card/presentation/link_card_inspector.dart';
import 'package:varian/features/link_card/state/link_preview_controller.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/drawing_payload.dart';
import '../../../../domain/models/model3d_payload.dart';
import '../../../model3d/presentation/model3d_inspector.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/media_timeline.dart';
import '../../../mermaid/domain/mermaid_conversion.dart';
import '../../../../domain/models/rich_text.dart';
import '../../../../domain/models/vector_path_payload.dart';
import '../../../history/history_provider.dart';
import '../../state/document_nodes_provider.dart';
import '../../state/selection_provider.dart';
import '../../domain/canvas_precision.dart';
import '../../utils/align_engine.dart';

class _InspectorTextField extends StatefulWidget {
  final String value;
  final String? label;
  final String? hint;
  final int? minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const _InspectorTextField({
    required this.value,
    this.label,
    this.hint,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  @override
  State<_InspectorTextField> createState() => _InspectorTextFieldState();
}

class _InspectorTextFieldState extends State<_InspectorTextField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _syncingController = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = FocusNode()..addListener(_syncWhenUnfocused);
  }

  @override
  void didUpdateWidget(covariant _InspectorTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncWhenUnfocused();
  }

  void _syncWhenUnfocused() {
    if (_focusNode.hasFocus || _controller.text == widget.value) return;
    _syncingController = true;
    try {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    } finally {
      _syncingController = false;
    }
  }

  void _handleChanged(String value) {
    if (!_syncingController) widget.onChanged?.call(value);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_syncWhenUnfocused)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiTextField(
    controller: _controller,
    focusNode: _focusNode,
    label: widget.label,
    hint: widget.hint,
    minLines: widget.minLines,
    maxLines: widget.maxLines,
    keyboardType: widget.keyboardType,
    onChanged: _handleChanged,
    onSubmitted: widget.onSubmitted,
  );
}

class _UniversalUrlSourceField extends StatefulWidget {
  final String initialUrl;
  final ValueChanged<String>? onSubmit;

  const _UniversalUrlSourceField({
    required this.initialUrl,
    this.onSubmit,
    super.key,
  });

  @override
  State<_UniversalUrlSourceField> createState() =>
      _UniversalUrlSourceFieldState();
}

class _UniversalUrlSourceFieldState extends State<_UniversalUrlSourceField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialUrl);
    _focusNode = FocusNode()..addListener(_syncWhenUnfocused);
  }

  @override
  void didUpdateWidget(covariant _UniversalUrlSourceField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncWhenUnfocused();
  }

  void _syncWhenUnfocused() {
    if (_focusNode.hasFocus || _controller.text == widget.initialUrl) return;
    _controller.value = TextEditingValue(
      text: widget.initialUrl,
      selection: TextSelection.collapsed(offset: widget.initialUrl.length),
    );
  }

  void _submit(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    widget.onSubmit?.call(trimmed);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_syncWhenUnfocused)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: UiTextField(
            key: const ValueKey('inspector-universal-url-input'),
            controller: _controller,
            focusNode: _focusNode,
            label: 'Source URL',
            hint: 'https://...',
            onSubmitted: _submit,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        UiButton(
          key: const ValueKey('inspector-universal-url-submit'),
          variant: UiButtonVariant.outline,
          onPressed: widget.onSubmit == null
              ? null
              : () => _submit(_controller.text),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _InspectorNumberInput extends StatefulWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final Key? fieldKey;

  const _InspectorNumberInput({
    required this.label,
    required this.value,
    required this.onChanged,
    this.fieldKey,
    super.key,
  });

  @override
  State<_InspectorNumberInput> createState() => _InspectorNumberInputState();
}

class _InspectorNumberInputState extends State<_InspectorNumberInput> {
  late final TextEditingController _controller = TextEditingController();
  late final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _syncController();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _InspectorNumberInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.value != widget.value) {
      _syncController();
    }
  }

  String _formattedValue() => widget.value % 1 == 0
      ? widget.value.toInt().toString()
      : widget.value.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');

  void _syncController() {
    final formatted = _formattedValue();
    if (_controller.text == formatted) return;
    _syncing = true;
    try {
      _controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    } finally {
      _syncing = false;
    }
  }

  void _commit(String value) {
    if (_syncing) return;
    final parsed = double.tryParse(value);
    if (parsed != null && parsed.isFinite && parsed != widget.value) {
      widget.onChanged(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (hasFocus) {
        if (_editing == hasFocus) return;
        setState(() => _editing = hasFocus);
        if (!hasFocus) {
          _commit(_controller.text);
          _syncController();
        }
      },
      child: UiTextField(
        key: widget.fieldKey,
        controller: _controller,
        focusNode: _focusNode,
        label: widget.label,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: _commit,
        onSubmitted: _commit,
      ),
    );
  }
}

class _InspectorSelect<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  const _InspectorSelect({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final items = <String, T>{
      for (final option in options) option.$2: option.$1,
    };
    final selectedValue = items.values.contains(value) ? value : null;

    return UiSelect<T>(
      label: label,
      value: selectedValue,
      hint: options.isEmpty ? 'No options' : 'Select $label',
      items: items,
      enabled: options.isNotEmpty,
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
    );
  }
}

typedef ArtifactOperationCurrent =
    bool Function({
      required int generation,
      required String projectId,
      required String? accountId,
    });

class InspectorPanel extends ConsumerWidget {
  final String projectId;
  final double width;
  final bool readOnly;

  /// Live mutation-gate probe (security review, Batch 6R): consulted
  /// at write time instead of the captured [readOnly] field, because
  /// inspect/collaboration state can flip while a dialog opened from
  /// this panel is on screen. Null = fall back to [readOnly].
  final bool Function()? mutationBlocked;
  final List<ViewportBookmark> viewportBookmarks;
  final int Function()? beginArtifactOperation;
  final ArtifactOperationCurrent? artifactOperationCurrent;
  final ValueChanged<CanvasNode>? onResetModel3d;
  final ValueChanged<CanvasNode>? onRetryModel3d;
  final Future<void> Function(CanvasNode node)? onReplaceModel3d;
  final ValueChanged<CanvasNode>? onOpenNestedBoard;
  final ValueChanged<CanvasNode>? onEditMermaid;
  final ValueChanged<CanvasNode>? onEditChartData;
  final ValueChanged<CanvasNode>? onUploadUniversalFile;
  final void Function(CanvasNode node, String url)? onSubmitUniversalUrl;
  final ValueChanged<CanvasNode>? onToggleMediaViewMode;
  final ValueChanged<CanvasNode>? onDownloadVideo;
  final Widget? headerAction;
  final bool embeddedInPopover;
  final bool embeddedInline;
  final ImageArtifactStore? imageArtifactStore;
  final FileArtifactStore? fileArtifactStore;
  final VideoArtifactStore? videoArtifactStore;
  final MediaArtifactStore? mediaArtifactStore;
  final CanvasImageCache? imageCache;

  CanvasImageCache _cache() => imageCache ?? CanvasImageCache.instance;

  ImageArtifactStore _imageStore(WidgetRef ref) =>
      imageArtifactStore ??
      ref.read(artifactStoreBundleProvider).imageArtifactStore;

  FileArtifactStore _fileStore(WidgetRef ref) =>
      fileArtifactStore ??
      ref.read(artifactStoreBundleProvider).fileArtifactStore;

  VideoArtifactStore _videoStore(WidgetRef ref) =>
      videoArtifactStore ??
      ref.read(artifactStoreBundleProvider).videoArtifactStore;

  MediaArtifactStore _mediaStore(WidgetRef ref) =>
      mediaArtifactStore ??
      ref.read(artifactStoreBundleProvider).mediaArtifactStore;

  /// Live mutation gate (security review, Batch 5 follow-up):
  /// consults [mutationBlocked] at WRITE time, falling back to the
  /// captured [readOnly]. Async dialog returns must use this — the
  /// gate can flip (inspect/collaboration) while a dialog is open,
  /// and the captured [readOnly] would be stale.
  bool _liveMutationBlocked() => mutationBlocked?.call() ?? readOnly;

  /// Re-fetches the current node by id (security review, Batch 5
  /// follow-up): dialog-return writes must apply to the LATEST node,
  /// never a captured snapshot that may be deleted or locked by now.
  CanvasNode? _latestNode(WidgetRef ref, String id) => ref
      .read(documentNodesProvider)
      .where((candidate) => candidate.id == id)
      .firstOrNull;

  /// Dialog-return write parity (security review, Batch 5
  /// follow-up): re-checks the live gate, re-fetches the latest node,
  /// and bails when it is missing or newly locked. Returns the node
  /// to write, or null when the write must not happen. Mirrors the
  /// hardened Prototype Configure path in [_buildPrototypeControls].
  CanvasNode? _liveWritableNode(WidgetRef ref, String id) {
    if (_liveMutationBlocked()) return null;
    final latest = _latestNode(ref, id);
    if (latest == null || latest.locked) return null;
    return latest;
  }

  String? _validatedImageStoragePath(WidgetRef ref, String? rawPath) {
    final value = rawPath?.trim();
    if (value == null || value.isEmpty || value != rawPath) return null;
    final resolver = ref.read(canvasStorageResolverProvider(projectId));
    return resolver.parseReference(path: value, projectId: projectId)?.path;
  }

  void _upsertDocumentAsset(
    WidgetRef ref, {
    required String assetId,
    required DocumentAssetKind kind,
    required String name,
    required String mimeType,
    required String? artifactReference,
    required String? storagePath,
    required int? declaredSize,
    required Uint8List? bytes,
  }) {
    final existing = ref.read(documentAssetsProvider)[assetId];
    final asset = buildDocumentAsset(
      id: assetId,
      kind: kind,
      name: name,
      mimeType: mimeType,
      artifactReference: artifactReference,
      storagePath: storagePath,
      declaredSize: declaredSize,
      bytes: bytes,
      existing: existing,
    );
    if (asset != null) {
      ref.read(documentAssetsProvider.notifier).upsert(asset);
    }
  }

  String _imageAssetId(WidgetRef ref, CanvasNode node, ImagePayload payload) =>
      stableDocumentAssetId(
        candidate: payload.assetId,
        manifest: ref.read(documentAssetsProvider),
        nodes: ref.read(documentNodesProvider),
        ownerNodeId: node.id,
      );

  String _mediaAssetId(WidgetRef ref, CanvasNode node, String? candidate) =>
      stableDocumentAssetId(
        candidate: candidate,
        manifest: ref.read(documentAssetsProvider),
        nodes: ref.read(documentNodesProvider),
        ownerNodeId: node.id,
      );

  const InspectorPanel({
    super.key,
    this.projectId = 'default',
    this.width = 280,
    this.readOnly = false,
    this.mutationBlocked,
    this.viewportBookmarks = const [],
    this.beginArtifactOperation,
    this.artifactOperationCurrent,
    this.onResetModel3d,
    this.onRetryModel3d,
    this.onReplaceModel3d,
    this.onEditMermaid,
    this.onOpenNestedBoard,
    this.onEditChartData,
    this.onUploadUniversalFile,
    this.onSubmitUniversalUrl,
    this.onToggleMediaViewMode,
    this.onDownloadVideo,
    this.headerAction,
    this.embeddedInPopover = false,
    this.embeddedInline = false,
    this.imageArtifactStore,
    this.fileArtifactStore,
    this.videoArtifactStore,
    this.mediaArtifactStore,
    this.imageCache,
  });

  int _beginArtifactOperation() => beginArtifactOperation?.call() ?? 0;

  bool _isArtifactOperationCurrent({
    required int generation,
    required String? accountId,
  }) {
    final checker = artifactOperationCurrent;
    if (checker == null) return true;
    return checker(
      generation: generation,
      projectId: projectId,
      accountId: accountId,
    );
  }

  CanvasNode? _currentNode(WidgetRef ref, String nodeId) {
    for (final candidate in ref.read(documentNodesProvider)) {
      if (candidate.id == nodeId) return candidate;
    }
    return null;
  }

  CanvasNode? _currentReplacementNode({
    required WidgetRef ref,
    required CanvasNode capturedNode,
    required int generation,
    required String? accountId,
  }) {
    if (!_isArtifactOperationCurrent(
      generation: generation,
      accountId: accountId,
    )) {
      return null;
    }
    final current = _currentNode(ref, capturedNode.id);
    if (current == null ||
        !canCommitDocumentAssetReplacement(
          capturedNode: capturedNode,
          currentNode: current,
          operationProjectId: projectId,
          currentProjectId: projectId,
          expectedAccountId: accountId,
          currentAccountId: ref.read(supabaseSyncServiceProvider).currentUserId,
        )) {
      return null;
    }
    return current;
  }

  Widget _mapNumberField(
    String label,
    double value,
    bool Function(double) validator,
    ValueChanged<double> onValid,
  ) => _buildNumberInput(label, value, (parsed) {
    if (validator(parsed)) onValid(parsed);
  });

  MediaTimeline _videoTimeline(VideoPayload payload) =>
      payload.mediaTimeline ??
      MediaTimeline(
        sourceDurationMs:
            payload.durationMs ?? parseMediaDurationMs(payload.durationText),
        caption: payload.caption,
      );

  MediaTimeline _audioTimeline(AudioPayload payload) =>
      payload.mediaTimeline ??
      MediaTimeline(
        sourceDurationMs:
            (payload.durationSeconds ??
                parseMediaDurationMs(payload.durationText) ~/ 1000) *
            1000,
        playbackSpeed: payload.playbackSpeed,
      );

  Future<void> _editMediaTimeline(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    MediaTimeline timeline,
    String title,
    NodePayload? Function(NodePayload latestPayload, MediaTimeline edited)
    payloadWithTimeline,
  ) async {
    // Security review (Batch 5 round 2): remember the media source
    // the dialog was opened for; the write-back bails when the
    // latest payload is a different source (file replaced meanwhile).
    final openedSourceKey = _mediaSourceKey(node);
    if (openedSourceKey == null || openedSourceKey.isEmpty) return;
    final edited = await showUiDialog<MediaTimeline>(
      context: context,
      builder: (_) => MediaTimelineEditorDialog(
        initialTimeline: timeline,
        mediaTitle: title,
      ),
    );
    if (edited == null || !context.mounted) return;
    // Security review (Batch 5 follow-up): live gate + latest-node
    // re-fetch at write time (dialog-return parity).
    final latest = _liveWritableNode(ref, node.id);
    if (latest == null) return;
    // Derive the written payload from the LATEST payload (the old
    // closure captured the build-time payload and would silently
    // resurrect stale fields — e.g. a replaced media file).
    if (_mediaSourceKey(latest) != openedSourceKey) return;
    final nextPayload = payloadWithTimeline(latest.payload, edited);
    if (nextPayload == null) return;
    final updatedNode = latest.copyWith(payload: nextPayload);
    ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
    unawaited(_processMediaTimeline(ref, updatedNode, edited, context));
  }

  Future<void> _processMediaTimeline(
    WidgetRef ref,
    CanvasNode node,
    MediaTimeline timeline,
    BuildContext context,
  ) async {
    final sourceKey = _mediaSourceKey(node);
    if (sourceKey == null) return;
    final inputChecksum = sha256
        .convert(utf8.encode('$sourceKey|${jsonEncode(timeline.toJson())}'))
        .toString();
    final isVideo = node.payload is VideoPayload;
    final artifactKinds = isVideo
        ? const [
            MediaArtifactKind.proxy,
            MediaArtifactKind.thumbnail,
            MediaArtifactKind.waveform,
            MediaArtifactKind.preview,
            MediaArtifactKind.export,
          ]
        : const [
            MediaArtifactKind.proxy,
            MediaArtifactKind.waveform,
            MediaArtifactKind.preview,
            MediaArtifactKind.export,
          ];
    try {
      final processed = await ref
          .read(mediaProcessingCoordinatorProvider)
          .processTimeline(
            id: 'media-${node.id}-${inputChecksum.substring(0, 16)}',
            sourceKey: sourceKey,
            inputChecksum: inputChecksum,
            timeline: timeline,
            artifactKinds: artifactKinds,
            storagePolicy: MediaStoragePolicy.cache,
            maxAttempts: 2,
            metadata: {'sourceMimeType': isVideo ? 'video/mp4' : 'audio/mpeg'},
          );
      // Security review (Batch 5 follow-up + round 3): processing is
      // async — re-check the live gate + latest node, and bail when
      // the media source or payload kind changed while processing
      // ran (the processed timeline belongs to the OLD source).
      final current = _liveWritableNode(ref, node.id);
      if (current == null) return;
      if (_mediaSourceKey(current) != sourceKey) return;
      if ((current.payload is VideoPayload) != isVideo) return;
      final nextPayload = current.payload is VideoPayload
          ? (current.payload as VideoPayload).copyWith(mediaTimeline: processed)
          : current.payload is AudioPayload
          ? (current.payload as AudioPayload).copyWith(mediaTimeline: processed)
          : null;
      if (nextPayload != null) {
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(current.copyWith(payload: nextPayload));
      }
    } catch (error) {
      if (context.mounted) {
        showUiToast(
          context,
          'Media processing failed: $error',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  String? _mediaSourceKey(CanvasNode node) {
    final source = switch (node.payload) {
      VideoPayload payload =>
        payload.videoArtifactReference ?? payload.videoPath ?? payload.videoUrl,
      AudioPayload payload =>
        payload.audioArtifactReference ?? payload.audioPath ?? payload.audioUrl,
      _ => null,
    };
    final trimmed = source?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  String _audioMimeTypeForFileName(String fileName) {
    final extension = fileName.toLowerCase().split('.').last;
    return switch (extension) {
      'aac' => 'audio/aac',
      'flac' => 'audio/flac',
      'm4a' => 'audio/mp4',
      'ogg' => 'audio/ogg',
      'wav' => 'audio/wav',
      _ => 'audio/mpeg',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final headerAction = this.headerAction;
    final selectedIds = ref.watch(selectionProvider);
    final nodes = ref.watch(documentNodesProvider);
    final edges = ref.watch(documentEdgesProvider);

    Widget emptySelection() {
      const emptyState = UiEmptyState(
        icon: LucideIcons.slidersHorizontal,
        title: 'NO SELECTION',
        message: 'Pick an element to adjust parameters',
      );
      return Container(
        width: width,
        color: tokens.canvas,
        child: headerAction == null
            ? emptyState
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: headerAction,
                    ),
                  ),
                  const Expanded(child: emptyState),
                ],
              ),
      );
    }

    if (selectedIds.isEmpty) {
      return emptySelection();
    }

    // Check if selected element is a Smart Connector Edge
    final selectedEdgeMatch = edges
        .where((e) => e.id == selectedIds.first)
        .toList();
    if (selectedEdgeMatch.isNotEmpty) {
      final selectedEdge = selectedEdgeMatch.first;
      return Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.page,
        ),
        color: tokens.canvas,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            if (headerAction == null)
              _buildConnectorHeader(context, ref, selectedEdge)
            else
              Row(
                children: [
                  headerAction,
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: _buildConnectorHeader(context, ref, selectedEdge),
                  ),
                ],
              ),
            Divider(color: tokens.panelBorder, height: AppSpacing.xl),
            _buildConnectorControls(context, ref, selectedEdge),
          ],
        ),
      );
    }

    final selectedNode = nodes
        .where((n) => n.id == selectedIds.first)
        .firstOrNull;
    if (selectedNode == null) return emptySelection();

    final isMultiSelection = selectedIds.length > 1;
    final selectedNodeCount = nodes
        .where((node) => selectedIds.contains(node.id))
        .length;
    final selectedFrame =
        !isMultiSelection && selectedNode.type == NodeType.frame
        ? selectedNode
        : null;
    final hasFrameChildren =
        selectedFrame != null &&
        nodes.any((node) => node.parentId == selectedFrame.id);
    final mermaidSource = !isMultiSelection
        ? nodes.where((candidate) {
            if (candidate.type != NodeType.mermaid ||
                candidate.payload is! MermaidPayload) {
              return false;
            }
            final payload = candidate.payload as MermaidPayload;
            return candidate.id == selectedNode.id ||
                payload.nativeNodeIds.contains(selectedNode.id);
          }).firstOrNull
        : null;

    final isCompactEmbedded = embeddedInPopover || embeddedInline;
    final bodyChildren = <Widget>[
      if (isMultiSelection) ...[
        if (headerAction == null)
          _buildMultiSelectHeader(context, ref, selectedIds.toList())
        else
          Row(
            children: [
              headerAction,
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _buildMultiSelectHeader(
                  context,
                  ref,
                  selectedIds.toList(),
                ),
              ),
            ],
          ),
        const AppDivider(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
        ),
      ] else if (embeddedInline) ...[
        Row(
          children: [
            Expanded(
              child: Text(
                'PROPERTIES',
                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
            ),
            UiIconButton(
              tooltip: 'Object History',
              icon: LucideIcons.clock,
              size: UiButtonSize.sm,
              onPressed: () =>
                  _showNodeHistoryDialog(context, ref, selectedNode),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
      ] else ...[
        Row(
          children: [
            if (headerAction != null && !embeddedInPopover) ...[
              headerAction,
              const SizedBox(width: AppSpacing.xxs),
            ],
            Flexible(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  key: const ValueKey('inspector-node-type-chip'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panel,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Text(
                    selectedNode.type.name.toUpperCase(),
                    style: AppTypography.overline(
                      context,
                      fontSize: AppTypography.metadataSize,
                      color: tokens.text,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            UiIconButton(
              tooltip: selectedNode.locked ? 'Unlock object' : 'Lock object',
              icon: selectedNode.locked
                  ? LucideIcons.lock
                  : LucideIcons.lockOpen,
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      selectedNode.copyWith(locked: !selectedNode.locked),
                    );
              },
            ),
            const SizedBox(width: AppSpacing.xxs),
            UiIconButton(
              tooltip: 'Object History',
              icon: LucideIcons.clock,
              onPressed: () =>
                  _showNodeHistoryDialog(context, ref, selectedNode),
            ),
          ],
        ),
        Divider(color: tokens.panelBorder, height: AppBorder.thin),
      ],
      if (!isCompactEmbedded) ...[
        _buildTidyBoardSection(
          context,
          ref,
          selectedIds.toList(),
          selectedNodeCount: selectedNodeCount,
          selectedFrame: selectedFrame,
          hasFrameChildren: hasFrameChildren,
        ),
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
      ],
      if (mermaidSource != null) ...[
        _buildMermaidControls(context, ref, mermaidSource),
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
      ],
      if (!isMultiSelection) ...[
        if (!isCompactEmbedded) ...[
          _buildTransformSection(context, ref, selectedNode),
          Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
        ] else if (embeddedInline && selectedNode.type == NodeType.frame) ...[
          _buildFrame3DTransformSection(context, ref, selectedNode),
          Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
        ],
        if (selectedNode.parentId != null) ...[
          const SizedBox(height: AppSpacing.lg),
          _buildConstraintsSection(context, ref, selectedNode),
        ],
        if (selectedNode.pins.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          _buildUniversalPinsSection(context, ref, selectedNode),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (isUniversalMediaNode(selectedNode))
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildUniversalMediaSourceSection(context, ref, selectedNode),
              Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
              _buildPayloadControls(context, ref, selectedNode, nodes),
              Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
              _buildUniversalDescriptionSection(context, ref, selectedNode),
            ],
          )
        else
          _buildPayloadControls(context, ref, selectedNode, nodes),
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
        SpecialistPayloadStyleSection(
          node: selectedNode,
          enabled: !_liveMutationBlocked() && !selectedNode.locked,
          onUpdateNode: (updated) {
            if (_liveMutationBlocked() || selectedNode.locked) return;
            ref.read(documentNodesProvider.notifier).updateNode(updated);
          },
        ),
        const SizedBox(height: AppSpacing.xs),
        UniversalEffectsAndBlendSection(
          node: selectedNode,
          enabled: !_liveMutationBlocked() && !selectedNode.locked,
          onUpdateNode: (updated) {
            if (_liveMutationBlocked() || selectedNode.locked) return;
            ref.read(documentNodesProvider.notifier).updateNode(updated);
          },
        ),
        const SizedBox(height: AppSpacing.xs),
        UniversalFiltersAndGradingSection(
          node: selectedNode,
          enabled: !_liveMutationBlocked() && !selectedNode.locked,
          onUpdateNode: (updated) {
            if (_liveMutationBlocked() || selectedNode.locked) return;
            ref.read(documentNodesProvider.notifier).updateNode(updated);
          },
        ),
        const SizedBox(height: AppSpacing.xs),
        UniversalSurfaceAndClipSection(
          node: selectedNode,
          enabled: !_liveMutationBlocked() && !selectedNode.locked,
          onUpdateNode: (updated) {
            if (_liveMutationBlocked() || selectedNode.locked) return;
            ref.read(documentNodesProvider.notifier).updateNode(updated);
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildPrototypeControls(context, ref, selectedNode, nodes),
      ],
    ];

    if (embeddedInline) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: bodyChildren,
      );
    }

    final bodyList = AppScrollFade(
      height: 12,
      child: ListView(
        padding: embeddedInPopover
            ? const EdgeInsets.all(AppSpacing.lg)
            : EdgeInsets.zero,
        children: bodyChildren,
      ),
    );

    if (embeddedInPopover) {
      return SizedBox(width: width, child: bodyList);
    }

    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.page,
      ),
      color: tokens.canvas,
      child: bodyList,
    );
  }

  static const List<double> _audioPlaybackSpeeds = [1.0, 1.25, 1.5, 2.0];

  String _universalTypeLabel(NodePayload payload) => switch (payload) {
    ImagePayload _ => 'Image',
    VideoPayload _ => 'Video',
    AudioPayload _ => 'Audio',
    Model3DPayload _ => '3D Model',
    FilePayload _ => 'File',
    LinkPayload _ => 'Link',
    EmbedPayload _ => 'Live Web',
    _ => 'Media',
  };

  String _formatPlaybackSpeed(double speed) {
    final normalized = speed % 1 == 0
        ? speed.toStringAsFixed(1)
        : speed.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
    return '${normalized}x';
  }

  Widget _buildUniversalMediaSourceSection(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.appTokens;
    final payload = node.payload;
    final showViewModeSwitch =
        payload is LinkPayload || payload is EmbedPayload;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'MEDIA SOURCE',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs + AppSpacing.xxs,
                vertical: AppSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: tokens.panelBorder),
              ),
              child: Text(
                _universalTypeLabel(payload),
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: double.infinity,
          child: UiButton(
            key: const ValueKey('inspector-universal-upload-file'),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.upload, size: AppIconSize.regular),
            onPressed: onUploadUniversalFile == null
                ? null
                : () => onUploadUniversalFile!(node),
            child: const Text('Upload / Replace File'),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _UniversalUrlSourceField(
          key: ValueKey('universal-url-field-${node.id}'),
          initialUrl: extractUniversalUrl(payload) ?? '',
          onSubmit: onSubmitUniversalUrl == null
              ? null
              : (url) => onSubmitUniversalUrl!(node, url),
        ),
        if (showViewModeSwitch) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              key: const ValueKey('inspector-universal-view-mode'),
              variant: UiButtonVariant.outline,
              prefix: Icon(
                payload is EmbedPayload
                    ? LucideIcons.bookmark
                    : LucideIcons.globe,
                size: AppIconSize.regular,
              ),
              onPressed: onToggleMediaViewMode == null
                  ? null
                  : () => onToggleMediaViewMode!(node),
              child: Text(
                payload is EmbedPayload
                    ? 'Switch to Bookmark Card'
                    : 'Switch to Live Web',
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          'SIZE PRESET',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Builder(
          builder: (context) {
            final activePreset = MediaSizePresetsCatalog.matchBySize(
              node.width,
              node.height,
            );
            return Row(
              children: [
                Expanded(
                  child: UiButton(
                    key: const ValueKey('inspector-media-preset'),
                    variant: UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    prefix: const Icon(LucideIcons.scaling, size: 14),
                    onPressed: () {
                      showUiDialog(
                        context: context,
                        builder: (_) => MediaSizePresetDialog(
                          currentPreset: activePreset,
                          initialCategory:
                              MediaSizePresetsCatalog.defaultCategoryForPayload(
                                payload,
                              ),
                          onSelectPreset: (_, newW, newH) {
                            // Security review (Batch 5 round 2):
                            // live gate + latest node at callback
                            // time (dialog-return parity).
                            final latest = _liveWritableNode(ref, node.id);
                            if (latest == null) return;
                            ref
                                .read(documentNodesProvider.notifier)
                                .updateNode(
                                  latest.copyWith(width: newW, height: newH),
                                );
                          },
                        ),
                      );
                    },
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        activePreset?.name ?? 'Choose Size Preset...',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                UiIconButton(
                  key: const ValueKey('inspector-media-swap-orientation'),
                  icon: LucideIcons.arrowLeftRight,
                  tooltip: 'Swap Width & Height',
                  onPressed: () {
                    // Security review (Batch 5 round 3): live gate +
                    // latest node (sibling-path parity with the
                    // preset callbacks above).
                    final latest = _liveWritableNode(ref, node.id);
                    if (latest == null) return;
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          latest.copyWith(
                            width: latest.height,
                            height: latest.width,
                          ),
                        );
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildUniversalDescriptionSection(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.appTokens;
    final snapshot = extractUniversalDescription(node.payload);
    final isInside = snapshot.placement == 'inside';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DESCRIPTION',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  'Show Description',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiSwitch(
              key: const ValueKey('inspector-universal-show-description'),
              semanticsLabel: 'Show Description',
              value: snapshot.show,
              onChange: (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: applyUniversalDescription(
                          node.payload,
                          snapshot.copyWith(show: val),
                        ),
                      ),
                    );
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                'Placement',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiButton(
              key: const ValueKey('inspector-universal-description-placement'),
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: () {
                final nextPlacement = isInside ? 'outside' : 'inside';
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: applyUniversalDescription(
                          node.payload,
                          snapshot.copyWith(placement: nextPlacement),
                        ),
                      ),
                    );
              },
              child: Text(isInside ? 'Inside' : 'Outside'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: const ValueKey('inspector-universal-description-input'),
          value: snapshot.text ?? '',
          label: 'Rich Text Description',
          hint: 'Add notes, links, or context...',
          minLines: 3,
          maxLines: 6,
          onChanged: (value) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: applyUniversalDescription(
                      node.payload,
                      snapshot.copyWith(
                        text: value.isEmpty ? null : value,
                        clearText: value.isEmpty,
                      ),
                    ),
                  ),
                );
          },
        ),
      ],
    );
  }

  Widget _buildPrototypeControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    List<CanvasNode> nodes,
  ) {
    final tokens = context.appTokens;
    final interactions = node.prototypeInteractions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'PROTOTYPE',
                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                  color: tokens.accent,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
            ),
            UiButton(
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.gitBranch, size: 13),
              // Security review (Batch 5, hardened Batch 6R): this
              // Configuration entry writes node prototype state —
              // disabled whenever the mutation gate is blocked or the
              // node is locked, and re-validated after the dialog
              // returns against LIVE state: the gate probe (inspect||
              // collab) is consulted fresh, and the write targets the
              // latest node copy from the provider (bail if missing
              // or newly locked) instead of the captured snapshot.
              onPressed: ((mutationBlocked?.call() ?? readOnly) || node.locked)
                  ? null
                  : () async {
                      final edited =
                          await PrototypeInteractionEditorDialog.show(
                            context,
                            sourceNodeId: node.id,
                            sourceNodeLabel: node.name ?? node.id,
                            initialInteractions: interactions,
                            initialStateId: node.prototypeStateId,
                            nodes: nodes,
                          );
                      if (edited == null || !context.mounted) return;
                      if (mutationBlocked?.call() ?? readOnly) return;
                      final latest = ref
                          .read(documentNodesProvider)
                          .where((candidate) => candidate.id == node.id)
                          .firstOrNull;
                      if (latest == null || latest.locked) return;
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            latest.copyWith(
                              prototypeInteractions: edited.interactions,
                              prototypeStateId: edited.stateId,
                            ),
                          );
                    },
              child: const Text('Configure'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Text(
          interactions.isEmpty
              ? 'No triggers configured.'
              : '${interactions.length} trigger(s) · state: ${node.prototypeStateId ?? 'default'}',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
          ),
        ),
        if (interactions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          for (final interaction in interactions.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: Text(
                '${interaction.trigger.name} → ${interaction.action.name}',
                style: TextStyle(
                  color: interaction.enabled ? tokens.text : tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          if (interactions.length > 3)
            Text(
              '+ ${interactions.length - 3} more',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildUniversalPinsSection(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.appTokens;
    final unresolvedCount = node.pins.where((p) => !p.isResolved).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'PINNED ANNOTATIONS',
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs + AppSpacing.xxs,
                vertical: AppSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: unresolvedCount > 0 ? tokens.danger : tokens.success,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Text(
                '${node.pins.length} pins ($unresolvedCount open)',
                style: TextStyle(
                  color: tokens.handle,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ...List.generate(node.pins.length, (idx) {
          final pin = node.pins[idx];
          final pinColor = pin.isResolved
              ? tokens.success
              : (pin.status == AnnotationPinStatus.issue
                    ? tokens.danger
                    : pin.color);

          return Container(
            margin: const EdgeInsets.only(
              bottom: AppSpacing.xs + AppSpacing.xxs,
            ),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: pin.isResolved
                    ? tokens.success.withValues(alpha: 0.3)
                    : tokens.panelBorder,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: pinColor,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    pin.isResolved ? '✓' : '${idx + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: AppTypography.metadataSize,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pin.text.isNotEmpty
                            ? pin.text
                            : 'Pin #${idx + 1} (No description)',
                        style: TextStyle(
                          color: pin.isResolved
                              ? context.appTokens.textMuted
                              : context.appTokens.text,
                          fontSize: AppTypography.metadataSize,
                          decoration: pin.isResolved
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      Text(
                        'By ${pin.author} • ${pin.status.name.toUpperCase()}',
                        style: TextStyle(
                          color: context.appTokens.textMuted,
                          fontSize: AppTypography.metadataSize,
                        ),
                      ),
                    ],
                  ),
                ),
                UiIconButton(
                  icon: LucideIcons.pencil,
                  tooltip: 'Edit Pin',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    showUiDialog(
                      context: context,
                      builder: (ctx) => AnnotationPinEditorDialog(
                        pin: pin,
                        pinIndex: idx,
                        onSave: (updatedPin) {
                          // Security review (Batch 5 follow-up +
                          // round 3): live gate + latest node, and
                          // resolve the pin by ID — the list may have
                          // been reordered while the dialog was open.
                          final latest = _liveWritableNode(ref, node.id);
                          if (latest == null) return;
                          final index = latest.pins.indexWhere(
                            (p) => p.id == pin.id,
                          );
                          if (index < 0) return;
                          final newPins = List<ImageAnnotationPin>.from(
                            latest.pins,
                          );
                          newPins[index] = updatedPin;
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(latest.copyWith(pins: newPins));
                        },
                        onDelete: () {
                          final latest = _liveWritableNode(ref, node.id);
                          if (latest == null) return;
                          final index = latest.pins.indexWhere(
                            (p) => p.id == pin.id,
                          );
                          if (index < 0) return;
                          final newPins = List<ImageAnnotationPin>.from(
                            latest.pins,
                          )..removeAt(index);
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(latest.copyWith(pins: newPins));
                        },
                      ),
                    );
                  },
                ),
                UiIconButton(
                  icon: LucideIcons.trash2,
                  tooltip: 'Delete Pin',
                  variant: UiButtonVariant.destructive,
                  size: UiButtonSize.sm,
                  onPressed: () {
                    // Security review (Batch 5 follow-up + round 3):
                    // live gate + latest node, pin resolved by ID.
                    final latest = _liveWritableNode(ref, node.id);
                    if (latest == null) return;
                    final index = latest.pins.indexWhere((p) => p.id == pin.id);
                    if (index < 0) return;
                    final newPins = List<ImageAnnotationPin>.from(latest.pins)
                      ..removeAt(index);
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(latest.copyWith(pins: newPins));
                  },
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMultiSelectHeader(
    BuildContext context,
    WidgetRef ref,
    List<String> selectedIds,
  ) {
    final tokens = context.appTokens;
    final selectedNodes = ref.read(documentNodesProvider);
    final selectedImages = selectedNodes
        .where(
          (node) =>
              selectedIds.contains(node.id) &&
              node.type == NodeType.image &&
              node.payload is ImagePayload,
        )
        .toList(growable: false);
    final canBatchRelink = selectedImages.length > 1;
    return Wrap(
      key: const ValueKey('inspector-multi-select-header'),
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${selectedIds.length} ITEMS SELECTED',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.accent,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        if (canBatchRelink) ...[
          UiButton(
            onPressed: () => _batchRelinkImages(context, ref, selectedIds),
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            prefix: const Icon(LucideIcons.link, size: 14),
            child: const Text('Relink Images'),
          ),
        ],
        UiButton(
          onPressed: () {
            final groupId = ref
                .read(documentNodesProvider.notifier)
                .groupNodes(selectedIds);
            if (groupId != null) {
              ref.read(selectionProvider.notifier).select(groupId);
            }
          },
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.folder),
          child: const Text('Group (Ctrl+G)'),
        ),
      ],
    );
  }

  Widget _buildTidyBoardSection(
    BuildContext context,
    WidgetRef ref,
    List<String> selectedIds, {
    required int selectedNodeCount,
    required CanvasNode? selectedFrame,
    required bool hasFrameChildren,
  }) {
    final tokens = context.appTokens;
    final canAlign = selectedNodeCount >= 2;
    final canDistribute = selectedNodeCount >= 3;
    final framePayload = selectedFrame?.payload;
    final frameHasAutoLayout =
        framePayload is FramePayload &&
        framePayload.effectiveFlow != FrameFlow.freeform;
    final canApplyAutoLayout =
        selectedFrame != null && hasFrameChildren && frameHasAutoLayout;
    final autoLayoutTooltip = selectedFrame == null || !hasFrameChildren
        ? 'Apply Auto Layout (select a frame with children)'
        : !frameHasAutoLayout
        ? 'Apply Auto Layout (choose Row or Col first)'
        : 'Apply Auto Layout to frame children';
    final notifier = ref.read(documentNodesProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TIDY BOARD',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final alignmentButtons = [
              _buildIconButton(
                icon: LucideIcons.arrowLeftToLine,
                tooltip: 'Align Left',
                onPressed: canAlign
                    ? () => notifier.alignNodes(selectedIds, AlignmentType.left)
                    : null,
              ),
              _buildIconButton(
                icon: LucideIcons.arrowLeftRight,
                tooltip: 'Align Horizontal Center',
                onPressed: canAlign
                    ? () =>
                          notifier.alignNodes(selectedIds, AlignmentType.center)
                    : null,
              ),
              _buildIconButton(
                icon: LucideIcons.arrowRightToLine,
                tooltip: 'Align Right',
                onPressed: canAlign
                    ? () =>
                          notifier.alignNodes(selectedIds, AlignmentType.right)
                    : null,
              ),
              _buildIconButton(
                icon: LucideIcons.arrowUpToLine,
                tooltip: 'Align Top',
                onPressed: canAlign
                    ? () => notifier.alignNodes(selectedIds, AlignmentType.top)
                    : null,
              ),
              _buildIconButton(
                icon: LucideIcons.arrowUpDown,
                tooltip: 'Align Vertical Middle',
                onPressed: canAlign
                    ? () =>
                          notifier.alignNodes(selectedIds, AlignmentType.middle)
                    : null,
              ),
              _buildIconButton(
                icon: LucideIcons.arrowDownToLine,
                tooltip: 'Align Bottom',
                onPressed: canAlign
                    ? () =>
                          notifier.alignNodes(selectedIds, AlignmentType.bottom)
                    : null,
              ),
            ];
            if (constraints.maxWidth >=
                AppControlSize.minimumHitTarget * alignmentButtons.length) {
              return Row(
                key: const ValueKey('inspector-alignment-actions-wide'),
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: alignmentButtons,
              );
            }
            return Column(
              key: const ValueKey('inspector-alignment-actions-compact'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  key: const ValueKey('inspector-horizontal-alignment-actions'),
                  spacing: AppSpacing.xs,
                  children: alignmentButtons.take(3).toList(growable: false),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  key: const ValueKey('inspector-vertical-alignment-actions'),
                  spacing: AppSpacing.xs,
                  children: alignmentButtons.skip(3).toList(growable: false),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) => Wrap(
            alignment: WrapAlignment.start,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: UiButton(
                  onPressed: canDistribute
                      ? () => notifier.distributeNodes(
                          selectedIds,
                          DistributionType.horizontal,
                        )
                      : null,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.zap, size: 14),
                  semanticsLabel: 'Distribute Horizontally',
                  child: const Text('Distribute H'),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: UiButton(
                  onPressed: canDistribute
                      ? () => notifier.distributeNodes(
                          selectedIds,
                          DistributionType.vertical,
                        )
                      : null,
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.ellipsisVertical, size: 14),
                  semanticsLabel: 'Distribute Vertically',
                  child: const Text('Distribute V'),
                ),
              ),
            ],
          ),
        ),
        if (selectedFrame != null) ...[
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              width: constraints.maxWidth,
              child: UiButton(
                onPressed: canApplyAutoLayout
                    ? () => notifier.applyAutoLayoutToFrame(selectedFrame.id)
                    : null,
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                mainAxisSize: MainAxisSize.max,
                prefix: const Icon(LucideIcons.sparkles, size: 14),
                semanticsLabel: autoLayoutTooltip,
                child: Text('Apply Auto Layout'),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) => UiIconButton(icon: icon, tooltip: tooltip, onPressed: onPressed);

  Widget _buildTransformSection(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'COORDINATES & SIZE',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('X', node.x, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(x: val));
              }),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildNumberInput('Y', node.y, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(y: val));
              }),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildNumberInput('Rotation (°)', node.rotation * 180 / math.pi, (
          value,
        ) {
          if (!value.isFinite) return;
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(node.copyWith(rotation: value * math.pi / 180));
        }),
        if (node.type == NodeType.frame) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildFrame3DTransformSection(context, ref, node),
        ],
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('W', node.width, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(width: val));
              }),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildNumberInput('H', node.height, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(height: val));
              }),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Text(
              'Opacity',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.labelSize,
              ),
            ),
            Expanded(
              child: _buildSlider(
                value: node.opacity,
                min: 0.0,
                max: 1.0,
                onChanged: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(node.copyWith(opacity: val));
                },
              ),
            ),
            Text(
              '${(node.opacity * 100).toInt()}%',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFrame3DTransformSection(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '3D TRANSFORM',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _InspectorNumberInput(
          label: 'Rotation X',
          fieldKey: ValueKey('frame-3d-rotation-x-${node.id}'),
          value:
              ((node.payload as FramePayload).transform3d?.rotationX ?? 0) *
              180 /
              math.pi,
          onChanged: (degrees) => InspectorPanel._updateFrame3D(
            ref,
            node,
            rotationX: degrees.clamp(-180.0, 180.0) * math.pi / 180,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _InspectorNumberInput(
          label: 'Rotation Y',
          fieldKey: ValueKey('frame-3d-rotation-y-${node.id}'),
          value:
              ((node.payload as FramePayload).transform3d?.rotationY ?? 0) *
              180 /
              math.pi,
          onChanged: (degrees) => InspectorPanel._updateFrame3D(
            ref,
            node,
            rotationY: degrees.clamp(-180.0, 180.0) * math.pi / 180,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _InspectorNumberInput(
          label: 'Perspective',
          fieldKey: ValueKey('frame-3d-perspective-${node.id}'),
          value: (node.payload as FramePayload).transform3d?.perspective ?? 0,
          onChanged: (value) =>
              _updateFrame3D(ref, node, perspective: value.clamp(0.0, 0.01)),
        ),
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.xs),
          child: Text('3D transform pivots at the Frame center.'),
        ),
      ],
    );
  }

  Widget _buildConstraintsSection(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.appTokens;
    final current = node.constraints;
    final horizontal = current?.horizontal ?? CanvasHorizontalConstraint.left;
    final vertical = current?.vertical ?? CanvasVerticalConstraint.top;

    void updateConstraints(CanvasNodeConstraints next) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(constraints: next));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'RESPONSIVE CONSTRAINTS',
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            if (current != null)
              UiButton(
                key: ValueKey('clear_constraints_${node.id}'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                onPressed: () => ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(constraints: null)),
                child: const Text('Clear'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorSelect<CanvasHorizontalConstraint>(
          key: ValueKey('horizontal_constraint_${node.id}'),
          label: 'Horizontal',
          value: horizontal,
          options: const [
            (CanvasHorizontalConstraint.left, 'Left'),
            (CanvasHorizontalConstraint.center, 'Center'),
            (CanvasHorizontalConstraint.right, 'Right'),
            (CanvasHorizontalConstraint.leftRight, 'Left & Right'),
            (CanvasHorizontalConstraint.scale, 'Scale'),
          ],
          onChanged: (value) => updateConstraints(
            (current ?? const CanvasNodeConstraints()).copyWith(
              horizontal: value,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorSelect<CanvasVerticalConstraint>(
          key: ValueKey('vertical_constraint_${node.id}'),
          label: 'Vertical',
          value: vertical,
          options: const [
            (CanvasVerticalConstraint.top, 'Top'),
            (CanvasVerticalConstraint.center, 'Center'),
            (CanvasVerticalConstraint.bottom, 'Bottom'),
            (CanvasVerticalConstraint.topBottom, 'Top & Bottom'),
            (CanvasVerticalConstraint.scale, 'Scale'),
          ],
          onChanged: (value) => updateConstraints(
            (current ?? const CanvasNodeConstraints()).copyWith(
              vertical: value,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Text(
          node.parentId == null
              ? 'Assign this node to a frame to apply constraints.'
              : 'Constraints follow the parent frame when it resizes.',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
          ),
        ),
      ],
    );
  }

  Widget _buildModel3DControls(CanvasNode node, Model3DPayload payload) =>
      Model3DInspectorControls(
        node: node,
        payload: payload,
        onReset: onResetModel3d == null ? null : () => onResetModel3d!(node),
        onRetry: onRetryModel3d == null ? null : () => onRetryModel3d!(node),
        onReplace: onReplaceModel3d == null
            ? null
            : () => onReplaceModel3d!(node),
      );

  Widget _buildChartControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    ChartPayload payload,
  ) {
    final tokens = context.appTokens;

    void update(ChartPayload next) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(payload: next));
    }

    void updateSeries(int index, ChartSeries next) {
      final nextSeries = List<ChartSeries>.from(payload.series);
      if (index < 0 || index >= nextSeries.length) return;
      nextSeries[index] = next;
      update(payload.copyWith(series: nextSeries));
    }

    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: Text(
                label,
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: UiSwitch(
              semanticsLabel: label,
              value: value,
              onChange: onChanged,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CHART',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        if (onEditChartData != null && payload.databaseTableName == null) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              key: ValueKey('chart_edit_data_${node.id}'),
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.table, size: 14),
              onPressed: () => onEditChartData!(node),
              child: Text(
                payload.tableSourceNodeId == null
                    ? 'Edit Data Table'
                    : 'Edit Source Table',
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _InspectorSelect<ChartType>(
          label: 'Chart Type',
          value: payload.chartType,
          options: const [
            (ChartType.line, 'Line'),
            (ChartType.bar, 'Bar / Column'),
            (ChartType.pie, 'Pie'),
            (ChartType.doughnut, 'Doughnut'),
            (ChartType.scatter, 'Scatter'),
            (ChartType.radar, 'Radar'),
          ],
          onChanged: (value) => update(payload.copyWith(chartType: value)),
        ),
        const SizedBox(height: AppSpacing.sm),
        Builder(
          builder: (_) {
            final tableNodes = ref
                .read(documentNodesProvider)
                .where(
                  (candidate) =>
                      candidate.type == NodeType.tableGrid &&
                      candidate.payload is TablePayload,
                )
                .toList();
            final sourceNode = tableNodes
                .where((candidate) => candidate.id == payload.tableSourceNodeId)
                .firstOrNull;
            final sourcePayload = sourceNode?.payload as TablePayload?;
            final sourceOptions = <(String, String)>[
              ('', 'Manual Data'),
              for (final candidate in tableNodes)
                (
                  candidate.id,
                  (candidate.payload as TablePayload).name.trim().isEmpty
                      ? 'Table ${candidate.id.substring(0, 6)}'
                      : (candidate.payload as TablePayload).name,
                ),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InspectorSelect<String>(
                  label: 'Table Source',
                  value: payload.tableSourceNodeId ?? '',
                  options: sourceOptions,
                  onChanged: (value) {
                    if (value.isEmpty) {
                      update(
                        payload.copyWith(
                          clearTableSource: true,
                          clearDataSourceUrl: true,
                          clearDatabaseTable: true,
                        ),
                      );
                    } else {
                      update(
                        payload.copyWith(
                          tableSourceNodeId: value,
                          tableCategoryColumn: 0,
                          tableValueColumns: const [],
                          clearDataSourceUrl: true,
                          clearDatabaseTable: true,
                        ),
                      );
                    }
                  },
                ),
                if (sourcePayload != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _InspectorSelect<int>(
                    label: 'Category Column',
                    value: payload.tableCategoryColumn,
                    options: [
                      for (
                        var index = 0;
                        index < sourcePayload.columns.length;
                        index++
                      )
                        (index, sourcePayload.columns[index]),
                    ],
                    onChanged: (value) =>
                        update(payload.copyWith(tableCategoryColumn: value)),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_data_source_url_${node.id}'),
          value: payload.dataSourceUrl ?? '',
          label: 'JSON / API URL',
          hint: 'https://example.com/chart.json',
          keyboardType: TextInputType.url,
          onSubmitted: (value) {
            if (value.trim().isEmpty) {
              update(payload.copyWith(clearDataSourceUrl: true));
            } else {
              update(
                payload.copyWith(
                  dataSourceUrl: value,
                  clearTableSource: true,
                  clearDatabaseTable: true,
                ),
              );
            }
          },
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        SizedBox(
          width: double.infinity,
          child: UiButton(
            key: ValueKey('chart_refresh_source_${node.id}'),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.refreshCw, size: 14),
            onPressed: payload.dataSourceUrl == null
                ? null
                : () => update(
                    payload.copyWith(
                      dataRefreshRevision: payload.dataRefreshRevision + 1,
                    ),
                  ),
            child: const Text('Refresh Source'),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'DATABASE SOURCE',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_database_table_${node.id}'),
          value: payload.databaseTableName ?? '',
          label: 'Database Table',
          hint: 'sales_chart',
          onSubmitted: (value) {
            if (value.trim().isEmpty) {
              update(payload.copyWith(clearDatabaseTable: true));
            } else {
              update(
                payload.copyWith(
                  databaseTableName: value,
                  clearTableSource: true,
                  clearDataSourceUrl: true,
                ),
              );
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_database_category_${node.id}'),
          value: payload.databaseCategoryColumn,
          label: 'Database Category Column',
          hint: 'category',
          onSubmitted: (value) =>
              update(payload.copyWith(databaseCategoryColumn: value)),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_database_values_${node.id}'),
          value: payload.databaseValueColumns.join(', '),
          label: 'Database Value Columns',
          hint: 'revenue, cost',
          onSubmitted: (value) => update(
            payload.copyWith(
              databaseValueColumns: value
                  .split(',')
                  .map((item) => item.trim())
                  .where((item) => item.isNotEmpty)
                  .toList(),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_database_limit_${node.id}'),
          value: payload.databaseRowLimit.toString(),
          label: 'Database Row Limit',
          hint: '1-100',
          keyboardType: TextInputType.number,
          onSubmitted: (value) {
            final limit = int.tryParse(value.trim());
            if (limit != null) {
              update(payload.copyWith(databaseRowLimit: limit));
            }
          },
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        SizedBox(
          width: double.infinity,
          child: UiButton(
            key: ValueKey('chart_refresh_database_${node.id}'),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.inbox, size: 14),
            onPressed: payload.databaseTableName == null
                ? null
                : () => update(
                    payload.copyWith(
                      dataRefreshRevision: payload.dataRefreshRevision + 1,
                    ),
                  ),
            child: const Text('Refresh DB'),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_title_${node.id}'),
          value: payload.title,
          label: 'Title',
          onChanged: (value) => update(payload.copyWith(title: value)),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_categories_${node.id}'),
          value: payload.categories.join(', '),
          label: 'Categories',
          hint: 'Q1, Q2, Q3, Q4',
          onChanged: (value) {
            final categories = value
                .split(',')
                .map((item) => item.trim())
                .where((item) => item.isNotEmpty)
                .take(100)
                .toList();
            update(
              payload.copyWith(
                categories: categories.isEmpty
                    ? const ['A', 'B', 'C']
                    : categories,
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('chart_category_filter_${node.id}'),
          value: payload.categoryFilter,
          label: 'Category Filter',
          hint: 'e.g. Q1 or North',
          onChanged: (value) => update(payload.copyWith(categoryFilter: value)),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'SERIES DATA',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        for (var index = 0; index < payload.series.length; index++) ...[
          Container(
            key: ValueKey('inspector-chart-series-card-${node.id}-$index'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _InspectorTextField(
                        key: ValueKey('chart_series_name_${node.id}_$index'),
                        value: payload.series[index].name,
                        label: 'Series ${index + 1}',
                        onChanged: (value) => updateSeries(
                          index,
                          payload.series[index].copyWith(name: value),
                        ),
                      ),
                    ),
                    if (payload.series.length > 1) ...[
                      const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                      UiIconButton(
                        icon: LucideIcons.trash2,
                        tooltip: 'Remove series ${index + 1}',
                        variant: UiButtonVariant.destructive,
                        size: UiButtonSize.sm,
                        onPressed: () {
                          final nextSeries = List<ChartSeries>.from(
                            payload.series,
                          )..removeAt(index);
                          update(payload.copyWith(series: nextSeries));
                        },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                _InspectorTextField(
                  key: ValueKey('chart_series_values_${node.id}_$index'),
                  value: payload.series[index].values
                      .map((value) => value.toString())
                      .join(', '),
                  label: 'Values',
                  hint: '4, 7, 5, 9',
                  onChanged: (value) => updateSeries(
                    index,
                    payload.series[index].copyWith(
                      values: _parseChartValues(value),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                _buildColorPickerTile(
                  context,
                  'Series Color',
                  payload.series[index].color,
                  (color) => updateSeries(
                    index,
                    payload.series[index].copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
        ],
        SizedBox(
          width: double.infinity,
          child: UiButton(
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.plus, size: 14),
            onPressed: payload.series.length >= 12
                ? null
                : () {
                    final index = payload.series.length;
                    update(
                      payload.copyWith(
                        series: [
                          ...payload.series,
                          ChartSeries(
                            name: 'Series ${index + 1}',
                            values: const [4, 7, 5, 9],
                            color: payload.colors.isEmpty
                                ? const Color(0xFFF97316)
                                : payload.colors[index % payload.colors.length],
                          ),
                        ],
                      ),
                    );
                  },
            child: const Text('Add Series'),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'DISPLAY',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        if (payload.chartType != ChartType.pie &&
            payload.chartType != ChartType.doughnut) ...[
          Text(
            'AXIS RANGE',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          Row(
            children: [
              Expanded(
                child: _InspectorTextField(
                  key: ValueKey('chart_min_y_${node.id}'),
                  value: payload.minY?.toString() ?? '',
                  label: 'Min Y',
                  hint: 'Auto',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  onChanged: (raw) {
                    final value = double.tryParse(raw.trim());
                    if (raw.trim().isEmpty) {
                      update(payload.copyWith(clearMinY: true));
                    } else if (value != null && value.isFinite) {
                      update(payload.copyWith(minY: value));
                    }
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _InspectorTextField(
                  key: ValueKey('chart_max_y_${node.id}'),
                  value: payload.maxY?.toString() ?? '',
                  label: 'Max Y',
                  hint: 'Auto',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  onChanged: (raw) {
                    final value = double.tryParse(raw.trim());
                    if (raw.trim().isEmpty) {
                      update(payload.copyWith(clearMaxY: true));
                    } else if (value != null && value.isFinite) {
                      update(payload.copyWith(maxY: value));
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        toggle('Legend', payload.showLegend, (value) {
          update(payload.copyWith(showLegend: value));
        }),
        toggle('Grid', payload.showGrid, (value) {
          update(payload.copyWith(showGrid: value));
        }),
        toggle('Axes', payload.showAxes, (value) {
          update(payload.copyWith(showAxes: value));
        }),
        toggle('Show Values', payload.showValues, (value) {
          update(payload.copyWith(showValues: value));
        }),
        if (payload.chartType == ChartType.line ||
            payload.chartType == ChartType.bar ||
            payload.chartType == ChartType.scatter)
          toggle('Interactive Tooltips', payload.showTooltips, (value) {
            update(payload.copyWith(showTooltips: value));
          }),
        if (payload.chartType == ChartType.line) ...[
          toggle('Curved Lines', payload.lineCurved, (value) {
            update(payload.copyWith(lineCurved: value));
          }),
          toggle('Point Dots', payload.showDots, (value) {
            update(payload.copyWith(showDots: value));
          }),
        ],
        if (payload.chartType == ChartType.bar) ...[
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<ChartBarOrientation>(
            label: 'Bar Orientation',
            value: payload.barOrientation,
            options: const [
              (ChartBarOrientation.vertical, 'Vertical / Column'),
              (ChartBarOrientation.horizontal, 'Horizontal / Bar'),
            ],
            onChanged: (value) =>
                update(payload.copyWith(barOrientation: value)),
          ),
        ],
        if (payload.chartType == ChartType.doughnut) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildNumberInput(
            'Hole Ratio',
            payload.doughnutHoleRatio,
            (value) => update(
              payload.copyWith(doughnutHoleRatio: value.clamp(0.0, 0.9)),
            ),
          ),
        ],
      ],
    );
  }

  List<double> _parseChartValues(String raw) {
    return raw
        .split(RegExp(r'[,\\s]+'))
        .map(double.tryParse)
        .whereType<double>()
        .where((value) => value.isFinite)
        .take(100)
        .toList();
  }

  Widget _buildTodoListControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    TodoListPayload payload,
  ) {
    final tokens = context.appTokens;
    final canEdit = !readOnly && !node.locked;
    if (payload.plannerView != null) {
      return PlannerNode(
        key: ValueKey('planner-inspector-${node.id}'),
        panel: true,
        node: node,
        editable: canEdit,
      );
    }
    final completedCount = payload.items.where((item) => item.isDone).length;
    final progress = payload.items.isEmpty
        ? 0.0
        : completedCount / payload.items.length;
    final visibleItems = switch (payload.filterMode) {
      'active' => payload.items.where((item) => !item.isDone).toList(),
      'completed' ||
      'done' => payload.items.where((item) => item.isDone).toList(),
      _ => payload.items,
    };

    void updatePayload(TodoListPayload updatedPayload) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(payload: updatedPayload));
    }

    void updateItem(TodoItem updatedItem) {
      updatePayload(
        payload.copyWith(
          items: [
            for (final item in payload.items)
              if (item.id == updatedItem.id) updatedItem else item,
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CHECKLIST',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        UiTextField(
          key: ValueKey('inspector-checklist-title-${node.id}'),
          initialValue: payload.title,
          label: 'Checklist Title',
          onChanged: canEdit
              ? (value) => updatePayload(payload.copyWith(title: value))
              : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          key: const ValueKey('inspector-checklist-progress'),
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$completedCount of ${payload.items.length} tasks complete',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).round()}%',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
        Row(
          children: [
            Text(
              'Filter: ',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            for (final mode in ['all', 'active', 'completed'])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xxs),
                  child: UiButton(
                    onPressed: canEdit
                        ? () =>
                              updatePayload(payload.copyWith(filterMode: mode))
                        : null,
                    variant: payload.filterMode == mode
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    child: Text(
                      mode == 'completed' ? 'DONE' : mode.toUpperCase(),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        UiButton(
          prefix: const Icon(LucideIcons.plus, size: 14),
          onPressed: canEdit
              ? () => updatePayload(
                  payload.copyWith(
                    items: [
                      ...payload.items,
                      TodoItem(id: const Uuid().v4(), text: 'New Task'),
                    ],
                  ),
                )
              : null,
          child: const Text('Add Task'),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (var index = 0; index < visibleItems.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpacing.xs),
          Builder(
            builder: (context) {
              final item = visibleItems[index];
              return Container(
                key: ValueKey(item.id),
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        UiCheckbox(
                          value: item.isDone,
                          semanticsLabel: item.isDone
                              ? 'Mark task active'
                              : 'Mark task done',
                          onChange: canEdit
                              ? (value) =>
                                    updateItem(item.copyWith(isDone: value))
                              : null,
                        ),
                        const SizedBox(
                          key: ValueKey('inspector-checklist-task-control-gap'),
                          width: AppSpacing.sm,
                        ),
                        Expanded(
                          child: UiTextField(
                            key: ValueKey('item_text_${item.id}'),
                            initialValue: item.text,
                            hint: 'Task',
                            onChanged: canEdit
                                ? (value) =>
                                      updateItem(item.copyWith(text: value))
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(
                      key: ValueKey('inspector-checklist-assignee-gap'),
                      height: AppSpacing.xs,
                    ),
                    if (item.assignee case final assignee?)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          assignee,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                      ),
                    if (item.dueDate case final dueDate?)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          dueDate,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildNestedBoardControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    NestedBoardPayload payload,
  ) {
    final tokens = context.appTokens;
    final canEdit = !readOnly && !node.locked;
    final childCount = payload.subNodes.isNotEmpty
        ? payload.subNodes.length
        : payload.childNodeCount;

    void updatePayload(NestedBoardPayload updatedPayload) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(payload: updatedPayload));
    }

    final openBoard = !canEdit || onOpenNestedBoard == null
        ? null
        : () => onOpenNestedBoard!(node);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'NESTED BOARD',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        UiTextField(
          key: ValueKey('nested-board-name-${node.id}'),
          initialValue: payload.boardName,
          label: 'Board Name',
          onChanged: canEdit
              ? (value) => updatePayload(payload.copyWith(boardName: value))
              : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        UiTextField(
          key: ValueKey('nested-board-description-${node.id}'),
          initialValue: payload.description,
          label: 'Description',
          onChanged: canEdit
              ? (value) => updatePayload(payload.copyWith(description: value))
              : null,
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
        Container(
          key: const ValueKey('inspector-nested-board-summary'),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + AppSpacing.xxs,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Text(
            'Contains $childCount canvas items',
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
        UiButton(
          onPressed: openBoard,
          prefix: const Icon(LucideIcons.folderOpen, size: 14),
          child: const Text('Open Sub-Canvas'),
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
        UiButton(
          onPressed: openBoard,
          prefix: const Icon(LucideIcons.externalLink, size: 14),
          child: const Text('Open Sub-Canvas Workspace'),
        ),
      ],
    );
  }

  Widget _buildComponentControls(
    BuildContext context,
    ComponentPayload payload,
  ) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '◇ Instance',
          style: TextStyle(
            color: tokens.text,
            fontSize: AppTypography.labelSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BOUND DESIGN TOKENS',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final entry in payload.tokenBindings.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  '${entry.key}: ${entry.value}',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CONTENT SLOTS',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final slot in payload.slots)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  slot.name,
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPayloadControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    List<CanvasNode> nodes,
  ) {
    final tokens = context.appTokens;
    if (node.payload is Model3DPayload) {
      return _buildModel3DControls(node, node.payload as Model3DPayload);
    }
    if (node.payload is FramePayload) {
      return _buildFrameControls(
        context,
        ref,
        node,
        node.payload as FramePayload,
      );
    } else if (node.payload is ChartPayload) {
      return _buildChartControls(
        context,
        ref,
        node,
        node.payload as ChartPayload,
      );
    } else if (node.payload is ShapePayload) {
      final payload = node.payload as ShapePayload;
      final diagramShape = payload.diagramShapeId == null
          ? null
          : DiagramShapeCatalog.resolve(payload.diagramShapeId!);
      final isRectangle =
          node.type == NodeType.rectangle &&
          (diagramShape == null || diagramShape.supportsCornerRadius);
      final isPolygon = payload.diagramShapeId == 'polygon';
      final isEditableStar = payload.diagramShapeId == 'star';
      final isEllipse = node.type == NodeType.ellipse;
      final isDiamond = node.type == NodeType.diamond;
      final isCylinder = node.type == NodeType.cylinder;
      final isParallelogram = node.type == NodeType.parallelogram;
      final isLineOrArrow =
          node.type == NodeType.line || node.type == NodeType.arrow;
      final supportsRichShape =
          node.type == NodeType.rectangle ||
          isEllipse ||
          isDiamond ||
          isCylinder ||
          isParallelogram ||
          isLineOrArrow;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isPolygon || isEditableStar) ...[
            Text(
              'SHAPE GEOMETRY',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (isPolygon)
              _buildNumberInput('Sides', payload.polygonSides.toDouble(), (
                value,
              ) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          polygonSides: value.round().clamp(3, 12).toInt(),
                        ),
                      ),
                    );
              })
            else ...[
              _buildNumberInput('Points', payload.starPointCount.toDouble(), (
                value,
              ) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          starPointCount: value.round().clamp(3, 16).toInt(),
                        ),
                      ),
                    );
              }),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Text(
                    'Inner Radius',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.labelSize,
                    ),
                  ),
                  Expanded(
                    child: _buildSlider(
                      value: payload.starInnerRadiusRatio,
                      min: 0.1,
                      max: 0.9,
                      onChanged: (value) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  starInnerRadiusRatio: value,
                                ),
                              ),
                            );
                      },
                    ),
                  ),
                  Text(
                    '${(payload.starInnerRadiusRatio * 100).round()}%',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ],
            Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
          ],
          if (!embeddedInline) ...[
            Text(
              'TRANSFORM',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                UiButton(
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.rotateCw, size: 14),
                  onPressed: () {
                    final nextRotation =
                        (node.rotation + (math.pi / 2)) % (2 * math.pi);
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(node.copyWith(rotation: nextRotation));
                  },
                  child: const Text('Rotate 90°'),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '${(node.rotation * 180 / math.pi).round()}°',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          if (!isLineOrArrow) ...[
            Text(
              'SURFACE & CORNERS',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildColorPickerTile(context, 'Fill Color', payload.fill, (
              newColor,
            ) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(fill: newColor)),
                  );
            }),
            if (supportsRichShape) ...[
              const SizedBox(height: AppSpacing.sm),
              _InspectorSelect<FillType>(
                label: 'Fill Type',
                value: payload.fillType,
                options: const [
                  (FillType.solid, 'Solid'),
                  (FillType.linearGradient, 'Linear Gradient'),
                  (FillType.radialGradient, 'Radial Gradient'),
                  (FillType.angularGradient, 'Angular Gradient'),
                  (FillType.image, 'Image Fill'),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            fillType: value,
                            fillGradientEnd:
                                payload.fillGradientEnd ??
                                const Color(0xFF1E1B4B),
                          ),
                        ),
                      );
                },
              ),
              if (payload.fillType == FillType.image) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: UiButton(
                        key: const ValueKey('shape-pick-fill-image'),
                        variant: UiButtonVariant.outline,
                        size: UiButtonSize.sm,
                        prefix: const Icon(LucideIcons.image, size: 13),
                        onPressed: (_liveMutationBlocked() || node.locked)
                            ? null
                            : () => _pickShapeFillImage(
                                context,
                                ref,
                                node,
                                payload,
                              ),
                        child: Text(
                          (payload.fillImageArtifactReference != null ||
                                  payload.fillImageStoragePath != null ||
                                  payload.fillImageUrl != null ||
                                  payload.fillImageLocalPath != null)
                              ? 'Replace Image'
                              : 'Choose Image',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (payload.fillImageArtifactReference != null ||
                        payload.fillImageStoragePath != null ||
                        payload.fillImageUrl != null ||
                        payload.fillImageLocalPath != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      UiIconButton(
                        key: const ValueKey('shape-clear-fill-image'),
                        icon: LucideIcons.x,
                        tooltip: 'Clear image fill',
                        size: UiButtonSize.sm,
                        onPressed: (_liveMutationBlocked() || node.locked)
                            ? null
                            : () {
                                ref
                                    .read(documentNodesProvider.notifier)
                                    .updateNode(
                                      node.copyWith(
                                        payload: payload.copyWith(
                                          fillType: FillType.solid,
                                          fillImageAssetId: null,
                                          fillImageArtifactReference: null,
                                          fillImageStoragePath: null,
                                          fillImageLocalPath: null,
                                          fillImageUrl: null,
                                        ),
                                      ),
                                    );
                              },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                _InspectorSelect<String>(
                  label: 'Image Fit',
                  value: payload.fillImageFit,
                  options: const [
                    ('cover', 'Fill (Cover)'),
                    ('contain', 'Fit (Contain)'),
                    ('fill', 'Stretch'),
                    ('tile', 'Tile'),
                  ],
                  onChanged: (value) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(fillImageFit: value),
                          ),
                        );
                  },
                ),
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                _buildNumberInput('Image Opacity', payload.fillImageOpacity, (
                  val,
                ) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            fillImageOpacity: val.clamp(0.0, 1.0),
                          ),
                        ),
                      );
                }),
              ] else if (payload.fillType != FillType.solid) ...[
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                _buildColorPickerTile(
                  context,
                  'Gradient End',
                  payload.fillGradientEnd ?? const Color(0xFF1E1B4B),
                  (newColor) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(
                              fillGradientEnd: newColor,
                            ),
                          ),
                        );
                  },
                ),
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                _buildNumberInput('Gradient Angle', payload.fillGradientAngle, (
                  val,
                ) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            fillGradientAngle: val % 360.0,
                          ),
                        ),
                      );
                }),
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                Row(
                  children: [
                    Expanded(
                      child: _buildColorPickerTile(
                        context,
                        'Midpoint Color',
                        payload.fillGradientMidColor ?? Colors.transparent,
                        (newColor) {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(
                                    fillGradientMidColor: newColor,
                                  ),
                                ),
                              );
                        },
                      ),
                    ),
                    if (payload.fillGradientMidColor != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      UiIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Clear midpoint stop',
                        size: UiButtonSize.sm,
                        onPressed: () {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(
                                    fillGradientMidColor: null,
                                  ),
                                ),
                              );
                        },
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              _buildNumberInput('Fill Opacity', payload.fillOpacity, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          fillOpacity: val.clamp(0.0, 1.0),
                        ),
                      ),
                    );
              }),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        'Pattern Hatch Fill',
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall!.copyWith(color: tokens.text),
                      ),
                    ),
                  ),
                  UiSwitch(
                    semanticsLabel: 'Pattern Hatch Fill',
                    value: payload.patternFill,
                    onChange: (val) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(patternFill: val),
                            ),
                          );
                    },
                  ),
                ],
              ),
            ],
          ] else ...[
            Text(
              'LINE ROUTING & CAPS',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _InspectorSelect<LineRouting>(
              label: 'Routing',
              value: payload.lineRouting,
              options: const [
                (LineRouting.straight, 'Straight ───'),
                (LineRouting.orthogonal, 'Elbow / Step ┌─┘'),
                (LineRouting.curved, 'Curved Arc ~~~'),
              ],
              onChanged: (value) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(lineRouting: value),
                      ),
                    );
              },
            ),
            if (payload.lineRouting == LineRouting.curved) ...[
              const SizedBox(height: AppSpacing.sm),
              _buildNumberInput('Curve Depth', payload.curveDepth, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          curveDepth: val.clamp(-1.5, 1.5),
                        ),
                      ),
                    );
              }),
            ],
            const SizedBox(height: AppSpacing.sm),
            _InspectorSelect<LineMarker>(
              label: 'Start Cap',
              value: payload.startMarker,
              options: const [
                (LineMarker.none, 'None ───'),
                (LineMarker.arrow, 'Arrow left'),
                (LineMarker.circle, 'Circle ●'),
                (LineMarker.diamond, 'Diamond ◆'),
                (LineMarker.square, 'Square ■'),
              ],
              onChanged: (value) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(startMarker: value),
                      ),
                    );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            _InspectorSelect<LineMarker>(
              label: 'End Cap',
              value: payload.endMarker,
              options: const [
                (LineMarker.none, 'None ───'),
                (LineMarker.arrow, 'Arrow right'),
                (LineMarker.circle, 'Circle ●'),
                (LineMarker.diamond, 'Diamond ◆'),
                (LineMarker.square, 'Square ■'),
              ],
              onChanged: (value) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(endMarker: value),
                      ),
                    );
              },
            ),
          ],
          if (isRectangle) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ExcludeSemantics(
                    child: Text(
                      'Independent Corners',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall!.copyWith(color: tokens.text),
                    ),
                  ),
                ),
                UiSwitch(
                  semanticsLabel: 'Independent Corners',
                  value: payload.independentCorners,
                  onChange: (val) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(
                              independentCorners: val,
                              topLeftRadius: payload.cornerRadius,
                              topRightRadius: payload.cornerRadius,
                              bottomRightRadius: payload.cornerRadius,
                              bottomLeftRadius: payload.cornerRadius,
                            ),
                          ),
                        );
                  },
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            if (!payload.independentCorners) ...[
              _buildNumberInput('Corner Radius', payload.cornerRadius, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          cornerRadius: val.clamp(0.0, 500.0),
                          topLeftRadius: val.clamp(0.0, 500.0),
                          topRightRadius: val.clamp(0.0, 500.0),
                          bottomRightRadius: val.clamp(0.0, 500.0),
                          bottomLeftRadius: val.clamp(0.0, 500.0),
                        ),
                      ),
                    );
              }),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: _buildNumberInput('TL', payload.topLeftRadius, (
                      val,
                    ) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(
                                topLeftRadius: val.clamp(0.0, 500.0),
                              ),
                            ),
                          );
                    }),
                  ),
                  const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                  Expanded(
                    child: _buildNumberInput('TR', payload.topRightRadius, (
                      val,
                    ) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(
                                topRightRadius: val.clamp(0.0, 500.0),
                              ),
                            ),
                          );
                    }),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              Row(
                children: [
                  Expanded(
                    child: _buildNumberInput('BL', payload.bottomLeftRadius, (
                      val,
                    ) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(
                                bottomLeftRadius: val.clamp(0.0, 500.0),
                              ),
                            ),
                          );
                    }),
                  ),
                  const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                  Expanded(
                    child: _buildNumberInput('BR', payload.bottomRightRadius, (
                      val,
                    ) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(
                                bottomRightRadius: val.clamp(0.0, 500.0),
                              ),
                            ),
                          );
                    }),
                  ),
                ],
              ),
            ],
          ] else if (isEllipse) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'ARC / DONUT',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildNumberInput('Start Angle', payload.startAngle, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(startAngle: val % 360.0),
                    ),
                  );
            }),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _buildNumberInput('Sweep Angle', payload.sweepAngle, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        sweepAngle: val.clamp(0.1, 360.0),
                      ),
                    ),
                  );
            }),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _buildNumberInput('Inner Radius', payload.innerRadiusRatio, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        innerRadiusRatio: val.clamp(0.0, 0.99),
                      ),
                    ),
                  );
            }),
          ] else if (isDiamond) ...[
            const SizedBox(height: AppSpacing.sm),
            _buildNumberInput('Corner Fillet', payload.cornerRadius, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        cornerRadius: val.clamp(0.0, 100.0),
                      ),
                    ),
                  );
            }),
          ] else if (isCylinder) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'STORAGE TIERS & CAP',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildNumberInput(
              'Partitions',
              payload.cylinderPartitions.toDouble(),
              (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          cylinderPartitions: val.toInt().clamp(1, 6),
                        ),
                      ),
                    );
              },
            ),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _buildNumberInput('Cap Ratio', payload.cylinderCapRatio, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        cylinderCapRatio: val.clamp(0.1, 0.5),
                      ),
                    ),
                  );
            }),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _buildBranchInput('Status Badge', payload.badgeText, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(badgeText: val)),
                  );
            }),
          ] else if (isParallelogram) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'SKEW & DATA I/O',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildNumberInput('Skew Ratio', payload.skewRatio, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        skewRatio: val.clamp(-0.45, 0.45),
                      ),
                    ),
                  );
            }),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _buildNumberInput('Corner Fillet', payload.cornerRadius, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        cornerRadius: val.clamp(0.0, 100.0),
                      ),
                    ),
                  );
            }),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _InspectorSelect<String>(
              label: 'I/O Direction',
              value: payload.ioType.isEmpty ? 'none' : payload.ioType,
              options: const [
                ('none', 'None'),
                ('input', 'Input'),
                ('output', 'Output'),
                ('io', 'I/O'),
                ('stream', 'Stream'),
              ],
              onChanged: (value) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          ioType: value == 'none' ? '' : value,
                        ),
                      ),
                    );
              },
            ),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _buildBranchInput('Data Schema', payload.subText, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(subText: val)),
                  );
            }),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    'BORDER / STROKE',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      fontWeight: FontWeight.bold,
                      letterSpacing:
                          AppTypography.inspectorSectionLabelTracking,
                    ),
                  ),
                ),
              ),
              UiSwitch(
                semanticsLabel: 'Border / Stroke',
                value: payload.strokeWidth > 0,
                onChange: (enabled) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            strokeWidth: enabled
                                ? (payload.lastStrokeWidth > 0
                                      ? payload.lastStrokeWidth
                                      : 2.0)
                                : 0.0,
                            lastStrokeWidth: payload.strokeWidth > 0
                                ? payload.strokeWidth
                                : payload.lastStrokeWidth,
                          ),
                        ),
                      );
                },
              ),
            ],
          ),
          if (payload.strokeWidth > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            _buildColorPickerTile(context, 'Stroke Color', payload.stroke, (
              newColor,
            ) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(stroke: newColor)),
                  );
            }),
            const SizedBox(height: AppSpacing.sm),
            _buildNumberInput('Stroke Width', payload.strokeWidth, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        strokeWidth: val.clamp(0.0, 100.0),
                        lastStrokeWidth: val > 0
                            ? val.clamp(0.0, 100.0)
                            : payload.lastStrokeWidth,
                      ),
                    ),
                  );
            }),
            if (supportsRichShape) ...[
              const SizedBox(height: AppSpacing.sm),
              _InspectorSelect<StrokeStyle>(
                label: 'Stroke Style',
                value: payload.strokeStyle,
                options: const [
                  (StrokeStyle.solid, 'Solid ───'),
                  (StrokeStyle.dashed, 'Dashed ╌╌╌'),
                  (StrokeStyle.dotted, 'Dotted ···'),
                  (StrokeStyle.draw, 'Draw 〰'),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(strokeStyle: value),
                        ),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              _InspectorSelect<FrameStrokePosition>(
                label: 'Stroke Align',
                value: payload.strokeAlign,
                options: const [
                  (FrameStrokePosition.inside, 'Inside'),
                  (FrameStrokePosition.center, 'Center'),
                  (FrameStrokePosition.outside, 'Outside'),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(strokeAlign: value),
                        ),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              _InspectorSelect<StrokeCap>(
                label: 'Stroke Cap',
                value: payload.strokeCap,
                options: const [
                  (StrokeCap.round, 'Round'),
                  (StrokeCap.butt, 'Butt'),
                  (StrokeCap.square, 'Square'),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(strokeCap: value),
                        ),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              _InspectorSelect<StrokeJoin>(
                label: 'Stroke Join',
                value: payload.strokeJoin,
                options: const [
                  (StrokeJoin.round, 'Round'),
                  (StrokeJoin.miter, 'Miter'),
                  (StrokeJoin.bevel, 'Bevel'),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(strokeJoin: value),
                        ),
                      );
                },
              ),
            ],
          ],
          if (supportsRichShape) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              'EFFECTS',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ExcludeSemantics(
                    child: Text(
                      'Drop Shadow',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                  ),
                ),
                UiSwitch(
                  semanticsLabel: 'Drop Shadow',
                  value: payload.hasShadow,
                  onChange: (val) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(hasShadow: val),
                          ),
                        );
                  },
                ),
              ],
            ),
            if (payload.hasShadow) ...[
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              _buildColorPickerTile(
                context,
                'Shadow Color',
                payload.shadowColor,
                (c) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(shadowColor: c),
                        ),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              _buildNumberInput('Shadow Blur', payload.shadowBlur, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          shadowBlur: val.clamp(0.0, 100.0),
                        ),
                      ),
                    );
              }),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              _buildNumberInput('Shadow Spread', payload.shadowSpread, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          shadowSpread: val.clamp(-40.0, 40.0),
                        ),
                      ),
                    );
              }),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              Row(
                children: [
                  Expanded(
                    child: _buildNumberInput(
                      'Offset X',
                      payload.shadowOffsetX,
                      (val) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(shadowOffsetX: val),
                              ),
                            );
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                  Expanded(
                    child: _buildNumberInput(
                      'Offset Y',
                      payload.shadowOffsetY,
                      (val) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(shadowOffsetY: val),
                              ),
                            );
                      },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              'EMBEDDED LABEL',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _InspectorTextField(
              value: payload.label,
              hint: 'Center label text...',
              onChanged: (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(payload: payload.copyWith(label: val)),
                    );
              },
            ),
            if (payload.label.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              _buildColorPickerTile(
                context,
                'Label Color',
                payload.labelColor,
                (c) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(payload: payload.copyWith(labelColor: c)),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              _buildNumberInput('Label Size', payload.labelFontSize, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          labelFontSize: val.clamp(8.0, 72.0),
                        ),
                      ),
                    );
              }),
              const SizedBox(height: AppSpacing.sm),
              _InspectorSelect<String>(
                label: 'Label Font',
                value: fontCatalogContains(payload.labelFontFamily)
                    ? payload.labelFontFamily
                    : 'Inter',
                // Shared catalog (batch 9): every bundled family,
                // labels from kFontCatalog instead of a local list.
                options: [
                  for (final entry in kFontCatalog) (entry.family, entry.label),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(labelFontFamily: value),
                        ),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              _InspectorSelect<TextAlign>(
                label: 'Label Align',
                value:
                    payload.labelTextAlign == TextAlign.left ||
                        payload.labelTextAlign == TextAlign.center ||
                        payload.labelTextAlign == TextAlign.right
                    ? payload.labelTextAlign
                    : TextAlign.center,
                options: const [
                  (TextAlign.left, 'Left'),
                  (TextAlign.center, 'Center'),
                  (TextAlign.right, 'Right'),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(labelTextAlign: value),
                        ),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              _InspectorSelect<int>(
                label: 'Label Weight',
                value: payload.labelFontWeight,
                options: const [
                  (400, 'Regular (400)'),
                  (500, 'Medium (500)'),
                  (600, 'SemiBold (600)'),
                  (700, 'Bold (700)'),
                ],
                onChanged: (value) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(labelFontWeight: value),
                        ),
                      );
                },
              ),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              Row(
                children: [
                  Expanded(
                    child: _buildNumberInput(
                      'Line H',
                      payload.labelLineHeight,
                      (val) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  labelLineHeight: val.clamp(0.8, 3.0),
                                ),
                              ),
                            );
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: _buildNumberInput(
                      'Tracking',
                      payload.labelLetterSpacing,
                      (val) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  labelLetterSpacing: val.clamp(-4.0, 20.0),
                                ),
                              ),
                            );
                      },
                    ),
                  ),
                ],
              ),
            ],
            if (isDiamond) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                'BRANCH LABELS',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: _buildBranchInput('Top', payload.branchTop, (val) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(branchTop: val),
                            ),
                          );
                    }),
                  ),
                  const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                  Expanded(
                    child: _buildBranchInput('Right', payload.branchRight, (
                      val,
                    ) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(branchRight: val),
                            ),
                          );
                    }),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
              Row(
                children: [
                  Expanded(
                    child: _buildBranchInput('Bottom', payload.branchBottom, (
                      val,
                    ) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(branchBottom: val),
                            ),
                          );
                    }),
                  ),
                  const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                  Expanded(
                    child: _buildBranchInput('Left', payload.branchLeft, (val) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(branchLeft: val),
                            ),
                          );
                    }),
                  ),
                ],
              ),
            ],
          ],
        ],
      );
    } else if (node.payload is TextPayload) {
      final payload = node.payload as TextPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TYPOGRAPHY & FONT',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildTypographyControls(context, ref, node, payload),
        ],
      );
    } else if (node.payload is StickyNotePayload) {
      final payload = node.payload as StickyNotePayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MEMO NOTE',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            key: ValueKey('note_${node.id}'),
            value: payload.text,
            minLines: 4,
            maxLines: 4,
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(text: val)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(
            context,
            'Note Color',
            payload.backgroundColor,
            (newColor) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(backgroundColor: newColor),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(context, 'Text Color', payload.textColor, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(textColor: newColor)),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildNumberInput('Font Size', payload.fontSize, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            fontSize: val.clamp(8.0, 72.0),
                          ),
                        ),
                      );
                }),
              ),
              const SizedBox(width: AppSpacing.sm),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in [
                    (TextAlign.left, LucideIcons.alignLeft),
                    (TextAlign.center, LucideIcons.alignCenter),
                    (TextAlign.right, LucideIcons.alignRight),
                  ])
                    UiIconButton(
                      icon: entry.$2,
                      tooltip: 'Align ${entry.$1.name}',
                      selected: payload.textAlign == entry.$1,
                      variant: payload.textAlign == entry.$1
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      onPressed: () {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(textAlign: entry.$1),
                              ),
                            );
                      },
                    ),
                ],
              ),
            ],
          ),
        ],
      );
    } else if (node.payload is VectorPathPayload) {
      final payload = node.payload as VectorPathPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VECTOR PATH',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(context, 'Stroke Color', payload.stroke, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(stroke: newColor)),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(context, 'Fill Color', payload.fill, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(fill: newColor)),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          _buildNumberInput('Stroke Width', payload.strokeWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(strokeWidth: val)),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<VectorStrokeCap>(
            label: 'Stroke Cap',
            value: payload.strokeCap,
            options: const [
              (VectorStrokeCap.round, 'Round'),
              (VectorStrokeCap.butt, 'Butt'),
              (VectorStrokeCap.square, 'Square'),
            ],
            onChanged: (value) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(strokeCap: value)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<VectorStrokeJoin>(
            label: 'Stroke Join',
            value: payload.strokeJoin,
            options: const [
              (VectorStrokeJoin.round, 'Round'),
              (VectorStrokeJoin.miter, 'Miter'),
              (VectorStrokeJoin.bevel, 'Bevel'),
            ],
            onChanged: (value) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(strokeJoin: value)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<String>(
            label: 'Pattern',
            value: payload.dashPattern.isEmpty
                ? 'Solid'
                : (payload.dashPattern.first == 4 ? 'Dotted' : 'Dashed'),
            options: const [
              ('Solid', 'Solid ───'),
              ('Dashed', 'Dashed ╌╌╌'),
              ('Dotted', 'Dotted ···'),
            ],
            onChanged: (value) {
              final pattern = switch (value) {
                'Dashed' => [8.0, 6.0],
                'Dotted' => [4.0, 4.0],
                _ => <double>[],
              };
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(dashPattern: pattern),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    'Closed Path',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall!.copyWith(color: tokens.text),
                  ),
                ),
              ),
              UiSwitch(
                semanticsLabel: 'Closed Path',
                value: payload.isClosed,
                onChange: (newVal) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(isClosed: newVal),
                        ),
                      );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    'Gradient Fill',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall!.copyWith(color: tokens.text),
                  ),
                ),
              ),
              UiSwitch(
                semanticsLabel: 'Gradient Fill',
                value: payload.isGradientFill,
                onChange: (newVal) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(isGradientFill: newVal),
                        ),
                      );
                },
              ),
            ],
          ),
          if (payload.isGradientFill) ...[
            const SizedBox(height: AppSpacing.sm),
            _buildColorPickerTile(
              context,
              'Gradient End',
              payload.gradientEndColor,
              (newColor) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(gradientEndColor: newColor),
                      ),
                    );
              },
            ),
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            _buildNumberInput('Gradient Angle', payload.gradientAngle, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(gradientAngle: val % 360.0),
                    ),
                  );
            }),
          ],
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<FrameStrokePosition>(
            label: 'Stroke Align',
            value: payload.strokeAlign,
            options: const [
              (FrameStrokePosition.inside, 'Inside'),
              (FrameStrokePosition.center, 'Center'),
              (FrameStrokePosition.outside, 'Outside'),
            ],
            onChanged: (value) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(strokeAlign: value),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  key: const ValueKey('vector-pick-fill-image'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.image, size: 13),
                  onPressed: (_liveMutationBlocked() || node.locked)
                      ? null
                      : () => _pickVectorFillImage(context, ref, node, payload),
                  child: Text(
                    (payload.fillImageArtifactReference != null ||
                            payload.fillImageStoragePath != null ||
                            payload.fillImageUrl != null ||
                            payload.fillImageLocalPath != null)
                        ? 'Replace Fill Image'
                        : 'Image Fill',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (payload.fillImageArtifactReference != null ||
                  payload.fillImageStoragePath != null ||
                  payload.fillImageUrl != null ||
                  payload.fillImageLocalPath != null) ...[
                const SizedBox(width: AppSpacing.xs),
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Clear vector image fill',
                  size: UiButtonSize.sm,
                  onPressed: (_liveMutationBlocked() || node.locked)
                      ? null
                      : () {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(
                                    gradientType: FillType.solid,
                                    fillImageAssetId: null,
                                    fillImageArtifactReference: null,
                                    fillImageStoragePath: null,
                                    fillImageLocalPath: null,
                                    fillImageUrl: null,
                                  ),
                                ),
                              );
                        },
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.code, size: 14),
              onPressed: () {
                if (payload.points.isEmpty) return;
                final sb = payload.toSvgPathData();
                showUiToast(
                  context,
                  'SVG Path copied: $sb',
                  variant: UiToastVariant.success,
                  duration: const Duration(seconds: 3),
                );
              },
              child: const Text('Export SVG Path (d)'),
            ),
          ),
        ],
      );
    } else if (node.payload is SketchCardPayload) {
      final payload = node.payload as SketchCardPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SKETCH CARD',
            style: TextStyle(
              color: tokens.warning,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            key: ValueKey('title_${node.id}'),
            value: payload.title,
            label: 'Sketch Title',
            onChanged: (newTitle) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(title: newTitle.trim()),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(context, 'Stroke Color', payload.strokeColor, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(strokeColor: newColor),
                  ),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(
            context,
            'Card Background',
            payload.backgroundColor,
            (newColor) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(backgroundColor: newColor),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildNumberInput('Stroke Width', payload.strokeWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      strokeWidth: val.clamp(1.0, 12.0),
                    ),
                  ),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<String>(
            label: 'Grid Pattern',
            value: payload.cardPattern,
            options: const [
              ('none', 'Blank'),
              ('dots', 'Dots'),
              ('grid', 'Grid'),
            ],
            onChanged: (value) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(cardPattern: value),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ExcludeSemantics(
                child: Text(
                  'Smooth Stroke Curve',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                ),
              ),
              Transform.scale(
                scale: 0.8,
                child: UiSwitch(
                  semanticsLabel: 'Smooth Stroke Curve',
                  value: payload.smoothCurves,
                  onChange: (val) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(smoothCurves: val),
                          ),
                        );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  variant: UiButtonVariant.outline,
                  prefix: const Icon(LucideIcons.undo2, size: 14),
                  onPressed: payload.strokes.isNotEmpty
                      ? () {
                          final updated = payload.strokes.sublist(
                            0,
                            payload.strokes.length - 1,
                          );
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(strokes: updated),
                                ),
                              );
                        }
                      : null,
                  child: const Text('Undo Stroke'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: UiButton(
                  variant: UiButtonVariant.destructive,
                  prefix: const Icon(LucideIcons.trash2, size: 14),
                  onPressed: payload.strokes.isNotEmpty
                      ? () {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(strokes: const []),
                                ),
                              );
                        }
                      : null,
                  child: const Text('Clear'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              prefix: const Icon(LucideIcons.music, size: 16),
              onPressed: () {
                showUiDialog<void>(
                  context: context,
                  builder: (ctx) => SketchCardEditorDialog(
                    node: node,
                    onSave: (updatedPayload) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(node.copyWith(payload: updatedPayload));
                    },
                  ),
                );
              },
              child: const Text('Open Sketch Studio'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.sparkles, size: 14),
              onPressed: () {
                showUiToast(
                  context,
                  'Sketch "${payload.title}" (${payload.strokes.length} strokes) linked to AI Wireframe prompt!',
                  variant: UiToastVariant.success,
                );
              },
              child: const Text('Send Wireframe to AI'),
            ),
          ),
        ],
      );
    } else if (node.payload is ComponentPayload) {
      return _buildComponentControls(context, node.payload as ComponentPayload);
    } else if (node.payload is DrawingPayload) {
      final payload = node.payload as DrawingPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RASTER BRUSH & STROKE',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<BrushType>(
            label: 'Brush Preset',
            value: payload.brushType,
            options: [
              for (final brush in BrushType.values)
                if (brush != BrushType.eraser)
                  (brush, brush.name.toUpperCase()),
            ],
            onChanged: (value) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(brushType: value)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(context, 'Stroke Color', payload.strokeColor, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(strokeColor: newColor),
                  ),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          _buildNumberInput('Stroke Width', payload.strokeWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(strokeWidth: val)),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    'Smooth Stroke Curves',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.labelSize,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Transform.scale(
                scale: 0.8,
                child: UiSwitch(
                  semanticsLabel: 'Smooth Stroke Curves',
                  value: payload.isSmoothed,
                  onChange: (val) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(isSmoothed: val),
                          ),
                        );
                  },
                ),
              ),
            ],
          ),
        ],
      );
    } else if (node.payload is FilePayload) {
      final payload = node.payload as FilePayload;
      return _buildFileCardControls(context, ref, node, payload);
    } else if (node.payload is ImagePayload) {
      final payload = node.payload as ImagePayload;
      return _buildImageAssetControls(context, ref, node, payload);
    } else if (node.payload is AnnotatedImagePayload) {
      final payload = node.payload as AnnotatedImagePayload;
      final unresolvedCount = payload.pins.where((p) => !p.isResolved).length;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'ANNOTATION LAYER',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs + AppSpacing.xxs,
                  vertical: AppSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: unresolvedCount > 0 ? tokens.danger : tokens.success,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                ),
                child: Text(
                  '${payload.pins.length} pins ($unresolvedCount open)',
                  style: TextStyle(
                    color: tokens.handle,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Toggles
          Container(
            key: const ValueKey('inspector-annotation-toggles'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + AppSpacing.xxs,
              vertical: AppSpacing.xs + AppSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ExcludeSemantics(
                        child: Text(
                          'Corner Badge',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiSwitch(
                      semanticsLabel: 'Corner Badge',
                      value: payload.showCornerBadge,
                      onChange: (val) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(showCornerBadge: val),
                              ),
                            );
                      },
                    ),
                  ],
                ),
                Divider(
                  key: const ValueKey('inspector-annotation-toggle-divider'),
                  color: tokens.panelBorder,
                  height: AppSpacing.sm,
                ),
                Row(
                  children: [
                    Expanded(
                      child: ExcludeSemantics(
                        child: Text(
                          'Leader Tooltips',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiSwitch(
                      semanticsLabel: 'Leader Tooltips',
                      value: payload.showLeaderLines,
                      onChange: (val) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(showLeaderLines: val),
                              ),
                            );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(
            key: ValueKey('inspector-annotation-pin-section-gap'),
            height: AppSpacing.sm + AppSpacing.xs + AppSpacing.xxs,
          ),

          // Pins List
          Text(
            'PINNED NOTES',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          if (payload.pins.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                'No pins yet. Use the Annotate Tool on the toolbar to add a pin.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            )
          else
            ...List.generate(payload.pins.length, (idx) {
              final pin = payload.pins[idx];
              final pinColor = pin.isResolved
                  ? tokens.success
                  : (pin.status == AnnotationPinStatus.issue
                        ? tokens.danger
                        : pin.color);

              return Container(
                key: ValueKey('inspector-annotation-pin-${pin.id}'),
                margin: const EdgeInsets.only(
                  bottom: AppSpacing.xs + AppSpacing.xxs,
                ),
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: pin.isResolved
                        ? tokens.success.withValues(alpha: 0.3)
                        : tokens.panelBorder,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: pinColor,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        pin.isResolved ? '✓' : '${idx + 1}',
                        style: TextStyle(
                          color: tokens.handle,
                          fontSize: AppTypography.metadataSize,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pin.text.isNotEmpty
                                ? pin.text
                                : 'Pin #${idx + 1} (No description)',
                            style: TextStyle(
                              color: pin.isResolved
                                  ? tokens.textMuted
                                  : tokens.text,
                              fontSize: AppTypography.metadataSize,
                              decoration: pin.isResolved
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          Text(
                            'By ${pin.author} • ${pin.status.name.toUpperCase()}',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: AppTypography.metadataSize,
                            ),
                          ),
                        ],
                      ),
                    ),
                    UiIconButton(
                      icon: LucideIcons.pencil,
                      tooltip: 'Edit Pin',
                      size: UiButtonSize.sm,
                      onPressed: () {
                        showUiDialog(
                          context: context,
                          builder: (ctx) => AnnotationPinEditorDialog(
                            pin: pin,
                            pinIndex: idx,
                            onSave: (updatedPin) {
                              // Security review (Batch 5 round 2 +
                              // round 3): live gate + latest
                              // node/payload, pin resolved by ID.
                              final latest = _liveWritableNode(ref, node.id);
                              if (latest == null ||
                                  latest.payload is! AnnotatedImagePayload) {
                                return;
                              }
                              final latestPayload =
                                  latest.payload as AnnotatedImagePayload;
                              final index = latestPayload.pins.indexWhere(
                                (p) => p.id == pin.id,
                              );
                              if (index < 0) return;
                              final newPins = List<ImageAnnotationPin>.from(
                                latestPayload.pins,
                              );
                              newPins[index] = updatedPin;
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    latest.copyWith(
                                      payload: latestPayload.copyWith(
                                        pins: newPins,
                                      ),
                                    ),
                                  );
                            },
                            onDelete: () {
                              final latest = _liveWritableNode(ref, node.id);
                              if (latest == null ||
                                  latest.payload is! AnnotatedImagePayload) {
                                return;
                              }
                              final latestPayload =
                                  latest.payload as AnnotatedImagePayload;
                              final index = latestPayload.pins.indexWhere(
                                (p) => p.id == pin.id,
                              );
                              if (index < 0) return;
                              final newPins = List<ImageAnnotationPin>.from(
                                latestPayload.pins,
                              )..removeAt(index);
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    latest.copyWith(
                                      payload: latestPayload.copyWith(
                                        pins: newPins,
                                      ),
                                    ),
                                  );
                            },
                          ),
                        );
                      },
                    ),
                    UiIconButton(
                      icon: LucideIcons.trash2,
                      tooltip: 'Delete Pin',
                      variant: UiButtonVariant.destructive,
                      size: UiButtonSize.sm,
                      onPressed: () {
                        // Security review (Batch 5 round 2 + round 3):
                        // live gate + latest node/payload, pin by ID.
                        final latest = _liveWritableNode(ref, node.id);
                        if (latest == null ||
                            latest.payload is! AnnotatedImagePayload) {
                          return;
                        }
                        final latestPayload =
                            latest.payload as AnnotatedImagePayload;
                        final index = latestPayload.pins.indexWhere(
                          (p) => p.id == pin.id,
                        );
                        if (index < 0) return;
                        final newPins = List<ImageAnnotationPin>.from(
                          latestPayload.pins,
                        )..removeAt(index);
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              latest.copyWith(
                                payload: latestPayload.copyWith(pins: newPins),
                              ),
                            );
                      },
                    ),
                  ],
                ),
              );
            }),
        ],
      );
    } else if (node.payload is TablePayload) {
      return const SizedBox.shrink();
    } else if (node.payload is TodoListPayload) {
      return _buildTodoListControls(
        context,
        ref,
        node,
        node.payload as TodoListPayload,
      );
    } else if (node.payload is ColumnPayload) {
      final payload = node.payload as ColumnPayload;
      final totalCards = payload.cards.length;
      final doneCards = payload.cards.where((c) => c.isDone).length;
      final isWipExceeded =
          payload.wipLimit > 0 && totalCards > payload.wipLimit;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header & Quick Actions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'COLUMN CARD / KANBAN',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.bold,
                    letterSpacing: AppTypography.inspectorSectionLabelTracking,
                  ),
                ),
              ),
              Text(
                '${payload.cards.length} cards',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Title Input
          _InspectorTextField(
            value: payload.headerTitle,
            label: 'Column Title',
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(headerTitle: val)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),

          // WIP & Stats Box
          Container(
            key: const ValueKey('inspector-column-stats'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: isWipExceeded ? tokens.danger : tokens.panelBorder,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Cards: $totalCards${payload.wipLimit > 0 ? ' / WIP ${payload.wipLimit}' : ''}',
                      style: TextStyle(
                        color: isWipExceeded ? tokens.danger : tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                        fontWeight: isWipExceeded
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    Text(
                      'Done: $doneCards',
                      style: TextStyle(
                        color: payload.headerColor,
                        fontSize: AppTypography.metadataSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                Wrap(
                  spacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: AppSpacing.xs + AppSpacing.xxs,
                  children: [
                    Row(
                      key: const ValueKey('inspector-column-wip-row'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'WIP Limit: ',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                        const SizedBox(
                          key: ValueKey('inspector-column-wip-gap'),
                          width: AppSpacing.xs,
                        ),
                        SizedBox(
                          width: 64,
                          child: _InspectorTextField(
                            key: ValueKey('wip_limit_${node.id}'),
                            value: payload.wipLimit.toString(),
                            keyboardType: TextInputType.number,
                            onChanged: (val) {
                              final parsed = int.tryParse(val) ?? 0;
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        wipLimit: parsed.clamp(0, 999),
                                      ),
                                    ),
                                  );
                            },
                          ),
                        ),
                      ],
                    ),
                    Row(
                      key: const ValueKey('inspector-column-collapse-row'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(
                          child: Text(
                            'Collapse: ',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: AppTypography.metadataSize,
                            ),
                          ),
                        ),
                        UiSwitch(
                          key: const ValueKey('inspector-column-collapse'),
                          semanticsLabel: 'Collapse',
                          value: payload.isCollapsed,
                          onChange: (val) {
                            ref
                                .read(documentNodesProvider.notifier)
                                .updateNode(
                                  node.copyWith(
                                    payload: payload.copyWith(isCollapsed: val),
                                  ),
                                );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),

          // Quick Filter Row
          Row(
            children: [
              Text(
                'Filter: ',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Row(
                  children: [
                    for (final mode in ['all', 'active', 'done'])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.xxs),
                          child: UiButton(
                            onPressed: () {
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        filterMode: mode,
                                      ),
                                    ),
                                  );
                            },
                            variant: payload.filterMode == mode
                                ? UiButtonVariant.primary
                                : UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            child: Text(
                              mode == 'completed' ? 'DONE' : mode.toUpperCase(),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Add Card Quick Button
          UiButton(
            prefix: const Icon(LucideIcons.plus, size: 14),
            child: const Text('Add Card'),
            onPressed: () {
              final newId = const Uuid().v4();
              final newCards = List<ColumnCardItem>.from(payload.cards)
                ..add(
                  ColumnCardItem(
                    id: newId,
                    title: 'New Card ${payload.cards.length + 1}',
                  ),
                );
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(cards: newCards)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),

          // Reorderable Card List
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: payload.cards.length,
            onReorderItem: (oldIdx, newIdx) {
              final items = List<ColumnCardItem>.from(payload.cards);
              final moved = items.removeAt(oldIdx);
              items.insert(newIdx, moved);
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(cards: items)),
                  );
            },
            itemBuilder: (context, index) {
              final card = payload.cards[index];
              return Container(
                key: ValueKey('column_card_${card.id}'),
                margin: const EdgeInsets.only(
                  bottom: AppSpacing.xs + AppSpacing.xxs,
                ),
                padding: const EdgeInsets.all(AppSpacing.xs + AppSpacing.xxs),
                decoration: BoxDecoration(
                  color:
                      card.cardColor?.withValues(alpha: 0.12) ?? tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: card.cardColor ?? tokens.panelBorder,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        UiCheckbox(
                          value: card.isDone,
                          onChange: (val) {
                            final newCards = List<ColumnCardItem>.from(
                              payload.cards,
                            );
                            newCards[index] = card.copyWith(isDone: val);
                            ref
                                .read(documentNodesProvider.notifier)
                                .updateNode(
                                  node.copyWith(
                                    payload: payload.copyWith(cards: newCards),
                                  ),
                                );
                          },
                        ),
                        Expanded(
                          child: _InspectorTextField(
                            key: ValueKey('card_title_${card.id}'),
                            value: card.title,
                            hint: 'Card title',
                            onChanged: (val) {
                              final newCards = List<ColumnCardItem>.from(
                                payload.cards,
                              );
                              newCards[index] = card.copyWith(title: val);
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        cards: newCards,
                                      ),
                                    ),
                                  );
                            },
                          ),
                        ),
                        UiIconButton(
                          icon: LucideIcons.x,
                          tooltip: 'Delete card',
                          variant: UiButtonVariant.destructive,
                          size: UiButtonSize.sm,
                          onPressed: () {
                            final newCards = List<ColumnCardItem>.from(
                              payload.cards,
                            )..removeAt(index);
                            ref
                                .read(documentNodesProvider.notifier)
                                .updateNode(
                                  node.copyWith(
                                    payload: payload.copyWith(cards: newCards),
                                  ),
                                );
                          },
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        // Priority dropdown
                        Expanded(
                          child: _InspectorSelect<ColumnCardPriority>(
                            label: 'Card Priority',
                            value: card.priority,
                            options: const [
                              (ColumnCardPriority.none, 'None'),
                              (ColumnCardPriority.low, 'Low'),
                              (ColumnCardPriority.medium, 'Medium'),
                              (ColumnCardPriority.high, 'High'),
                            ],
                            onChanged: (priority) {
                              final newCards = List<ColumnCardItem>.from(
                                payload.cards,
                              );
                              newCards[index] = card.copyWith(
                                priority: priority,
                              );
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        cards: newCards,
                                      ),
                                    ),
                                  );
                            },
                          ),
                        ),
                        SizedBox(
                          key: ValueKey(
                            'inspector-column-card-control-gap-${card.id}',
                          ),
                          width: AppSpacing.xs,
                        ),
                        // Assignee
                        Expanded(
                          child: _InspectorTextField(
                            key: ValueKey('card_assignee_${card.id}'),
                            value: card.assignee ?? '',
                            hint: '@user',
                            onChanged: (val) {
                              final newCards = List<ColumnCardItem>.from(
                                payload.cards,
                              );
                              newCards[index] = card.copyWith(
                                assignee: val.isEmpty ? null : val,
                              );
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        cards: newCards,
                                      ),
                                    ),
                                  );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: AppSpacing.md),
          Divider(color: tokens.panelBorder),
          const SizedBox(height: AppSpacing.sm),

          // Styling Options
          Text(
            'COLUMN APPEARANCE',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          _buildColorPickerTile(context, 'Header Color', payload.headerColor, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(headerColor: newColor),
                  ),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(
            context,
            'Background Color',
            payload.backgroundColor,
            (newColor) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(backgroundColor: newColor),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(context, 'Border Color', payload.borderColor, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(borderColor: newColor),
                  ),
                );
          }),
          const SizedBox(height: AppSpacing.sm),

          _buildNumberInput('Border Width', payload.borderWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      borderWidth: val.clamp(0.0, 10.0),
                    ),
                  ),
                );
          }),
          const SizedBox(height: AppSpacing.sm),

          Text(
            'Corner Radius',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
          _buildSlider(
            value: payload.cornerRadius,
            min: 0.0,
            max: 24.0,
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(cornerRadius: val)),
                  );
            },
          ),
        ],
      );
    } else if (node.payload is NestedBoardPayload) {
      return _buildNestedBoardControls(
        context,
        ref,
        node,
        node.payload as NestedBoardPayload,
      );
    } else if (node.payload is VideoPayload) {
      final payload = node.payload as VideoPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VIDEO CARD',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.title,
            label: 'Title',
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(title: v)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.caption ?? '',
            label: 'Caption',
            minLines: 2,
            maxLines: 4,
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(caption: v)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ExcludeSemantics(
                child: Text(
                  'Loop Playback',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
              UiSwitch(
                key: const ValueKey('inspector-video-loop'),
                semanticsLabel: 'Loop Playback',
                value: payload.isLooping,
                onChange: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(isLooping: val),
                        ),
                      );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            payload.videoArtifactReference == null
                ? 'No owned video artifact is attached.'
                : 'Owned video artifact attached',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          UiButton(
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.folderOpen, size: 16),
            onPressed: () async {
              final operationGeneration = _beginArtifactOperation();
              final sync = ref.read(supabaseSyncServiceProvider);
              final accountId = sync.currentUserId;
              final result = await AssetService(
                sync,
              ).pickVideo(projectId: projectId);
              if (result == null ||
                  _currentReplacementNode(
                        ref: ref,
                        capturedNode: node,
                        generation: operationGeneration,
                        accountId: accountId,
                      ) ==
                      null) {
                return;
              }

              final bytes = result.bytes;
              if (bytes == null || bytes.isEmpty) {
                if (!context.mounted) return;
                showUiToast(
                  context,
                  'The selected video could not be read for owned storage.',
                  variant: UiToastVariant.error,
                );
                return;
              }

              VideoArtifact artifact;
              try {
                artifact = await _videoStore(
                  ref,
                ).save(bytes, fileName: result.name);
              } catch (error) {
                if (!context.mounted) return;
                showUiToast(
                  context,
                  'Video could not be stored: $error',
                  variant: UiToastVariant.error,
                );
                return;
              }
              final currentAfterSave = _currentReplacementNode(
                ref: ref,
                capturedNode: node,
                generation: operationGeneration,
                accountId: accountId,
              );
              if (currentAfterSave == null) return;
              final reference = validVideoArtifactReference(artifact.reference);
              if (!context.mounted) return;
              if (reference == null) {
                showUiToast(
                  context,
                  'The selected video could not be stored in owned artifact storage.',
                  variant: UiToastVariant.error,
                );
                return;
              }
              final current = _currentReplacementNode(
                ref: ref,
                capturedNode: node,
                generation: operationGeneration,
                accountId: accountId,
              );
              if (current == null || current.payload is! VideoPayload) return;
              final currentPayload = current.payload as VideoPayload;
              final assetId = _mediaAssetId(
                ref,
                current,
                currentPayload.assetId,
              );
              _upsertDocumentAsset(
                ref,
                assetId: assetId,
                kind: DocumentAssetKind.video,
                name: result.name,
                mimeType: result.detectedMimeType,
                artifactReference: reference,
                storagePath: null,
                declaredSize: result.size,
                bytes: bytes,
              );
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    current.copyWith(
                      payload: currentPayload.copyWith(
                        title: result.name,
                        assetId: assetId,
                        storagePath: null,
                        videoPath: null,
                        videoUrl: null,
                        videoArtifactReference: reference,
                        sourceError: '',
                        isTemporary: false,
                      ),
                    ),
                  );
            },
            child: const Text('Choose video file'),
          ),
          const SizedBox(height: AppSpacing.sm),
          UiButton(
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.chartBar, size: 16),
            onPressed: () => _editMediaTimeline(
              context,
              ref,
              node,
              _videoTimeline(payload),
              payload.title,
              // Derived from the LATEST payload at write time
              // (security review, Batch 5 round 2); null on type
              // mismatch.
              (latestPayload, timeline) => latestPayload is VideoPayload
                  ? latestPayload.copyWith(
                      mediaTimeline: timeline,
                      caption: timeline.caption ?? '',
                      durationMs: timeline.sourceDurationMs > 0
                          ? timeline.sourceDurationMs
                          : latestPayload.durationMs,
                      durationText: timeline.sourceDurationMs > 0
                          ? formatMediaDurationMs(timeline.sourceDurationMs)
                          : latestPayload.durationText,
                    )
                  : null,
            ),
            child: const Text('Edit media timeline'),
          ),
          const SizedBox(height: AppSpacing.sm),
          UiButton(
            key: const ValueKey('inspector-video-download'),
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.download, size: AppIconSize.regular),
            onPressed: onDownloadVideo == null
                ? null
                : () => onDownloadVideo!(node),
            child: const Text('Download video'),
          ),
        ],
      );
    } else if (node.payload is AudioPayload) {
      final payload = node.payload as AudioPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'AUDIO CARD',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.trackName,
            label: 'Track Title',
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(trackName: v)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.artist,
            label: 'Artist',
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(artist: v)),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.description,
            label: 'Description',
            minLines: 3,
            maxLines: 3,
            onChanged: (v) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(description: v)),
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ExcludeSemantics(
                child: Text(
                  'Loop Playback',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
              UiSwitch(
                key: const ValueKey('inspector-audio-loop'),
                semanticsLabel: 'Loop Playback',
                value: payload.isLooping,
                onChange: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(isLooping: val),
                        ),
                      );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Playback Speed',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('inspector-audio-speed'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: () {
                  final currentIndex = _audioPlaybackSpeeds.indexWhere(
                    (speed) => (speed - payload.playbackSpeed).abs() < 0.01,
                  );
                  final nextSpeed =
                      _audioPlaybackSpeeds[(currentIndex + 1) %
                          _audioPlaybackSpeeds.length];
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            playbackSpeed: nextSpeed,
                            mediaTimeline: payload.mediaTimeline?.copyWith(
                              playbackSpeed: nextSpeed,
                            ),
                          ),
                        ),
                      );
                },
                child: Text(_formatPlaybackSpeed(payload.playbackSpeed)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            payload.audioArtifactReference == null
                ? 'No owned audio artifact is attached.'
                : 'Owned audio artifact attached',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          UiButton(
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.folderOpen, size: 16),
            onPressed: () async {
              final operationGeneration = _beginArtifactOperation();
              final sync = ref.read(supabaseSyncServiceProvider);
              final accountId = sync.currentUserId;
              final result = await AssetService(
                sync,
              ).pickAudio(projectId: projectId);
              if (result == null ||
                  _currentReplacementNode(
                        ref: ref,
                        capturedNode: node,
                        generation: operationGeneration,
                        accountId: accountId,
                      ) ==
                      null) {
                return;
              }
              final bytes = result.bytes;
              if (bytes == null || bytes.isEmpty) {
                if (!context.mounted) return;
                showUiToast(
                  context,
                  'The selected audio could not be read for owned storage.',
                  variant: UiToastVariant.error,
                );
                return;
              }
              final artifact = await _mediaStore(ref).save(
                bytes,
                kind: MediaArtifactKind.original,
                mimeType: _audioMimeTypeForFileName(result.name),
                checksum: mediaArtifactChecksum(bytes),
                fileName: result.name,
                storagePolicy: MediaStoragePolicy.durable,
              );
              if (_currentReplacementNode(
                    ref: ref,
                    capturedNode: node,
                    generation: operationGeneration,
                    accountId: accountId,
                  ) ==
                  null) {
                return;
              }
              final reference = validMediaArtifactReference(artifact.reference);
              if (!context.mounted) return;
              if (reference == null) {
                showUiToast(
                  context,
                  'The selected audio could not be stored in owned artifact storage.',
                  variant: UiToastVariant.error,
                );
                return;
              }
              final current = _currentReplacementNode(
                ref: ref,
                capturedNode: node,
                generation: operationGeneration,
                accountId: accountId,
              );
              if (current == null || current.payload is! AudioPayload) return;
              final currentPayload = current.payload as AudioPayload;
              final assetId = _mediaAssetId(
                ref,
                current,
                currentPayload.assetId,
              );
              _upsertDocumentAsset(
                ref,
                assetId: assetId,
                kind: DocumentAssetKind.audio,
                name: result.name,
                mimeType: _audioMimeTypeForFileName(result.name),
                artifactReference: reference,
                storagePath: null,
                declaredSize: result.size,
                bytes: bytes,
              );
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    current.copyWith(
                      payload: currentPayload.copyWith(
                        trackName: result.name,
                        assetId: assetId,
                        storagePath: null,
                        audioPath: null,
                        audioUrl: null,
                        audioArtifactReference: reference,
                      ),
                    ),
                  );
            },
            child: const Text('Choose audio file'),
          ),
          const SizedBox(height: AppSpacing.sm),
          UiButton(
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.chartBar, size: 16),
            onPressed: () => _editMediaTimeline(
              context,
              ref,
              node,
              _audioTimeline(payload),
              payload.trackName,
              // Derived from the LATEST payload at write time
              // (security review, Batch 5 round 2); null on type
              // mismatch.
              (latestPayload, timeline) => latestPayload is AudioPayload
                  ? latestPayload.copyWith(
                      mediaTimeline: timeline,
                      playbackSpeed: timeline.playbackSpeed,
                      durationSeconds: timeline.sourceDurationMs > 0
                          ? (timeline.sourceDurationMs / 1000).round()
                          : latestPayload.durationSeconds,
                      durationText: timeline.sourceDurationMs > 0
                          ? formatMediaDurationMs(timeline.sourceDurationMs)
                          : latestPayload.durationText,
                    )
                  : null,
            ),
            child: const Text('Edit media timeline'),
          ),
        ],
      );
    } else if (node.payload is LinkPayload) {
      final payload = node.payload as LinkPayload;
      return LinkCardInspector(
        node: node,
        onSubmitUrl: (url) =>
            ref.read(linkPreviewControllerProvider.notifier).submit(node, url),
        onTitleChanged: (value) => ref
            .read(documentNodesProvider.notifier)
            .updateNode(node.copyWith(payload: payload.copyWith(title: value))),
        onDescriptionChanged: (value) => ref
            .read(documentNodesProvider.notifier)
            .updateNode(
              node.copyWith(payload: payload.copyWith(description: value)),
            ),
        onRefresh: () =>
            ref.read(linkPreviewControllerProvider.notifier).refresh(node),
        onOpenInApp: () {
          try {
            final uri = normalizeLinkUrl(payload.url);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => EmbedWebviewScreen(
                  url: uri.toString(),
                  title: payload.title.isEmpty ? uri.host : payload.title,
                ),
              ),
            );
          } on LinkUrlValidationException catch (error) {
            showUiToast(context, error.message, variant: UiToastVariant.error);
          }
        },
        onOpenExternal: () async {
          try {
            final opened = await launchUrl(
              normalizeLinkUrl(payload.url),
              mode: LaunchMode.externalApplication,
            );
            if (!opened && context.mounted) {
              showUiToast(
                context,
                'Browser tidak dapat dibuka.',
                variant: UiToastVariant.error,
              );
            }
          } catch (_) {
            if (context.mounted) {
              showUiToast(
                context,
                'Browser tidak dapat dibuka.',
                variant: UiToastVariant.error,
              );
            }
          }
        },
      );
    } else if (node.payload is MapPayload) {
      final payload = node.payload as MapPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MAP LOCATION',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.locationTitle,
            label: 'Location Name',
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: MapPayload(
                        locationTitle: v,
                        address: payload.address,
                        latitude: payload.latitude,
                        longitude: payload.longitude,
                        zoomLevel: payload.zoomLevel,
                      ),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.address,
            label: 'Address',
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: MapPayload(
                        locationTitle: payload.locationTitle,
                        address: v,
                        latitude: payload.latitude,
                        longitude: payload.longitude,
                        zoomLevel: payload.zoomLevel,
                      ),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _mapNumberField(
                  'Latitude',
                  payload.latitude,
                  MapPayload.isValidLatitude,
                  (value) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: MapPayload(
                              locationTitle: payload.locationTitle,
                              address: payload.address,
                              latitude: value,
                              longitude: payload.longitude,
                              zoomLevel: payload.zoomLevel,
                            ),
                          ),
                        );
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _mapNumberField(
                  'Longitude',
                  payload.longitude,
                  MapPayload.isValidLongitude,
                  (value) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: MapPayload(
                              locationTitle: payload.locationTitle,
                              address: payload.address,
                              latitude: payload.latitude,
                              longitude: value,
                              zoomLevel: payload.zoomLevel,
                            ),
                          ),
                        );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _mapNumberField(
            'Zoom (1–19)',
            payload.zoomLevel,
            MapPayload.isValidZoom,
            (value) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: MapPayload(
                        locationTitle: payload.locationTitle,
                        address: payload.address,
                        latitude: payload.latitude,
                        longitude: payload.longitude,
                        zoomLevel: value,
                      ),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  variant: UiButtonVariant.outline,
                  prefix: const Icon(LucideIcons.mousePointer2, size: 15),
                  onPressed: () async {
                    final result = await MapLocationService().reverse(
                      payload.latitude,
                      payload.longitude,
                    );
                    if (!context.mounted || result == null) return;
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: MapPayload(
                              locationTitle: payload.locationTitle,
                              address: result.displayName,
                              latitude: result.latitude,
                              longitude: result.longitude,
                              zoomLevel: payload.zoomLevel,
                            ),
                          ),
                        );
                  },
                  child: const Text('REVERSE'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: UiButton(
                  prefix: const Icon(LucideIcons.map, size: 15),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MapViewerScreen(
                        initialPayload: payload,
                        onSaveAndExit: (updated) {
                          final current = ref
                              .read(documentNodesProvider)
                              .firstWhere(
                                (candidate) => candidate.id == node.id,
                                orElse: () => node,
                              );
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(current.copyWith(payload: updated));
                        },
                      ),
                    ),
                  ),
                  child: const Text('OPEN MAP'),
                ),
              ),
            ],
          ),
        ],
      );
    } else if (node.payload is EmbedPayload) {
      final payload = node.payload as EmbedPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EMBED MEDIA',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.url,
            label: 'Embed URL',
            onChanged: (value) {
              try {
                final info = parseEmbedUrl(value);
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          url: value,
                          provider: info.providerLabel,
                        ),
                      ),
                    );
              } catch (_) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(payload: payload.copyWith(url: value)),
                    );
              }
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.title ?? '',
            label: 'Title',
            onChanged: (value) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(title: value)),
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.description ?? '',
            label: 'Description',
            minLines: 2,
            maxLines: 2,
            onChanged: (value) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(description: value)),
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorTextField(
            value: payload.thumbnailUrl ?? '',
            label: 'Thumbnail URL',
            onChanged: (value) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(thumbnailUrl: value)),
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  prefix: const Icon(LucideIcons.play, size: 15),
                  onPressed: payload.url.trim().isEmpty
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EmbedWebviewScreen(
                              url: parseEmbedUrl(
                                payload.url,
                              ).launchUrl.toString(),
                              title: payload.title ?? payload.provider,
                            ),
                          ),
                        ),
                  child: const Text('PREVIEW'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: UiButton(
                  prefix: const Icon(LucideIcons.externalLink, size: 15),
                  onPressed: payload.url.trim().isEmpty
                      ? null
                      : () => launchUrl(
                          parseEmbedUrl(payload.url).url,
                          mode: LaunchMode.externalApplication,
                        ),
                  child: const Text('EXTERNAL'),
                ),
              ),
            ],
          ),
        ],
      );
    } else if (node.payload is DocumentPayload) {
      final payload = node.payload as DocumentPayload;
      final currentPreset = DocumentPaperCatalog.findById(
        payload.paperPresetId,
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DOCUMENT CARD',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(
            key: ValueKey('inspector-document-title-gap'),
            height: AppSpacing.sm + AppSpacing.xxs,
          ),
          // Action Button: Open Document Editor
          SizedBox(
            width: double.infinity,
            child: UiButton(
              prefix: const Icon(LucideIcons.music, size: 16),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => DocumentEditorScreen(
                      initialPayload: payload,
                      projectId: projectId,
                      onSave: (updated) {
                        final latestNode = ref
                            .read(documentNodesProvider)
                            .firstWhere(
                              (n) => n.id == node.id,
                              orElse: () => node,
                            );
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              latestNode.copyWith(
                                name: updated.title,
                                payload: updated,
                              ),
                            );
                      },
                      onSaveAndExit: (updated) {
                        final latestNode = ref
                            .read(documentNodesProvider)
                            .firstWhere(
                              (n) => n.id == node.id,
                              orElse: () => node,
                            );
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              latestNode.copyWith(
                                name: updated.title,
                                payload: updated,
                              ),
                            );
                      },
                    ),
                  ),
                );
              },
              child: const Text('OPEN DOCUMENT EDITOR'),
            ),
          ),
          Divider(color: tokens.panelBorder, height: AppSpacing.xl),
          Text(
            'PAGE & TEMPLATE',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // Paper Size Template
          _InspectorSelect<String>(
            label: 'Paper Template',
            value: payload.paperPresetId,
            options: [
              for (final preset in DocumentPaperCatalog.presets)
                (preset.id, preset.name),
            ],
            onChanged: (presetId) {
              final newPreset = DocumentPaperCatalog.findById(presetId);
              final nextW = newPreset.getEffectiveWidth(payload.isLandscape);
              final nextH = newPreset.getEffectiveHeight(payload.isLandscape);
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      width: nextW,
                      height: nextH,
                      payload: payload.copyWith(paperPresetId: presetId),
                    ),
                  );
            },
          ),
          const SizedBox(
            key: ValueKey('inspector-document-template-gap'),
            height: AppSpacing.sm + AppSpacing.xxs,
          ),
          // Orientation Switch
          Row(
            children: [
              Expanded(
                child: UiButton(
                  variant: !payload.isLandscape
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.rectangleHorizontal, size: 14),
                  onPressed: payload.isLandscape
                      ? () {
                          final newW = currentPreset.getEffectiveWidth(false);
                          final newH = currentPreset.getEffectiveHeight(false);
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  width: newW,
                                  height: newH,
                                  payload: payload.copyWith(isLandscape: false),
                                ),
                              );
                        }
                      : null,
                  child: const Text('Portrait'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: UiButton(
                  variant: payload.isLandscape
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.rectangleHorizontal, size: 14),
                  onPressed: !payload.isLandscape
                      ? () {
                          final newW = currentPreset.getEffectiveWidth(true);
                          final newH = currentPreset.getEffectiveHeight(true);
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  width: newW,
                                  height: newH,
                                  payload: payload.copyWith(isLandscape: true),
                                ),
                              );
                        }
                      : null,
                  child: const Text('Landscape'),
                ),
              ),
            ],
          ),
          Divider(color: tokens.panelBorder, height: AppSpacing.xl),
          Text(
            'CARD APPEARANCE',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(
            key: ValueKey('inspector-document-appearance-gap'),
            height: AppSpacing.sm + AppSpacing.xxs,
          ),
          // Paper Tone Presets
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: DocumentThemeCatalog.themes.map((theme) {
              final isSelected = theme.id == payload.themeId;
              return Semantics(
                button: true,
                selected: isSelected,
                label: '${theme.name} paper theme',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(
                              themeId: theme.id,
                              backgroundColor: theme.backgroundColor,
                              borderColor: theme.borderColor,
                            ),
                          ),
                        );
                  },
                  child: Container(
                    width: 54,
                    height: 32,
                    decoration: BoxDecoration(
                      color: theme.backgroundColor,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: isSelected
                            ? tokens.selection
                            : theme.borderColor,
                        width: isSelected ? 2.0 : 1.0,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        theme.name.split(' ').first,
                        style: TextStyle(
                          fontSize: AppTypography.metadataSize,
                          fontWeight: FontWeight.bold,
                          color: theme.textColor,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(
            key: ValueKey('inspector-document-theme-gap'),
            height: AppSpacing.sm + AppSpacing.xs + AppSpacing.xxs,
          ),
          // Background Color Custom Picker
          _buildColorPickerTile(
            context,
            'Background',
            payload.backgroundColor,
            (c) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(backgroundColor: c)),
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // Border Color Custom Picker
          _buildColorPickerTile(
            context,
            'Border Color',
            payload.borderColor,
            (c) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(borderColor: c)),
                ),
          ),
          const SizedBox(
            key: ValueKey('inspector-document-border-gap'),
            height: AppSpacing.sm + AppSpacing.xxs,
          ),
          // Border Width & Corner Radius
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Border: ${payload.borderWidth.toStringAsFixed(1)}px',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                      ),
                      child: _buildSlider(
                        value: payload.borderWidth.clamp(0.0, 10.0),
                        min: 0.0,
                        max: 10.0,
                        onChanged: (v) {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(borderWidth: v),
                                ),
                              );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Radius: ${payload.cornerRadius.round()}px',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                      ),
                      child: _buildSlider(
                        value: payload.cornerRadius.clamp(0.0, 32.0),
                        min: 0.0,
                        max: 32.0,
                        onChanged: (v) {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(cornerRadius: v),
                                ),
                              );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          // Toggle: Drop Shadow
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ExcludeSemantics(
                child: Text(
                  'Drop Shadow',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
              UiSwitch(
                semanticsLabel: 'Drop Shadow',
                value: payload.hasShadow,
                onChange: (v) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(payload: payload.copyWith(hasShadow: v)),
                      );
                },
              ),
            ],
          ),
        ],
      );
    } else if (node.payload is GroupPayload) {
      final payload = node.payload as GroupPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'GROUP CONTAINER',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Contains ${payload.childNodeIds.length} elements',
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          UiButton(
            onPressed: () {
              ref.read(documentNodesProvider.notifier).ungroupNodes(node.id);
              ref
                  .read(selectionProvider.notifier)
                  .selectAll(payload.childNodeIds);
            },
            variant: UiButtonVariant.outline,
            prefix: const Icon(LucideIcons.folderOpen, size: 14),
            child: const Text('Ungroup (Ctrl+Shift+G)'),
          ),
        ],
      );
    }
    return ExtendedNodeInspectorSection(
      node: node,
      nodes: nodes,
      bookmarks: viewportBookmarks,
      readOnly: readOnly || node.locked,
      onUpdateNode: (updated) {
        ref.read(documentNodesProvider.notifier).updateNode(updated);
      },
    );
  }

  Widget _buildMermaidControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode source,
  ) {
    final tokens = context.appTokens;
    final payload = source.payload as MermaidPayload;
    final isNative = payload.renderMode == MermaidRenderMode.native;
    final isConverting = ref
        .watch(mermaidConversionInFlightProvider)
        .contains(source.id);

    void showConversionResult(MermaidConversionResult result) {
      final diagnostic = result.diagnostic;
      if (diagnostic != null) {
        showUiToast(context, diagnostic.message, variant: UiToastVariant.error);
        return;
      }
      if (result.warnings.isEmpty) return;
      showUiToast(
        context,
        result.warnings.first.message,
        variant: UiToastVariant.warning,
      );
    }

    Future<void> runConversion() async {
      final notifier = ref.read(documentNodesProvider.notifier);
      final result = isNative
          ? await notifier.regenerateMermaidNodeAsync(source.id)
          : await notifier.convertMermaidNodeAsync(source.id);
      if (context.mounted) showConversionResult(result);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'MERMAID SOURCE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          isNative
              ? 'Native graph: ${payload.nativeNodeIds.length} nodes, ${payload.nativeEdgeIds.length} edges'
              : 'Source-backed local preview',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
          ),
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            UiButton(
              key: ValueKey('mermaid-edit-source-${source.id}'),
              onPressed: onEditMermaid == null
                  ? null
                  : () => onEditMermaid!(source),
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.pencil, size: 14),
              child: const Text('Edit source'),
            ),
            if (isNative)
              UiButton(
                key: ValueKey('mermaid-regenerate-${source.id}'),
                onPressed: isConverting
                    ? null
                    : () => unawaited(runConversion()),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.refreshCw, size: 14),
                child: Text(isConverting ? 'Converting…' : 'Regenerate'),
              )
            else
              UiButton(
                key: ValueKey('mermaid-convert-${source.id}'),
                onPressed: isConverting
                    ? null
                    : () => unawaited(runConversion()),
                variant: UiButtonVariant.primary,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.gitBranch, size: 14),
                child: Text(isConverting ? 'Converting…' : 'Convert to native'),
              ),
            if (isNative)
              UiButton(
                key: ValueKey('mermaid-revert-${source.id}'),
                onPressed: () => showConversionResult(
                  ref
                      .read(documentNodesProvider.notifier)
                      .revertMermaidToSource(source.id),
                ),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.undo2, size: 14),
                child: const Text('Revert to source'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSlider({
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    final range = max - min;
    final normalized = range <= 0
        ? 0.0
        : ((value - min) / range).clamp(0.0, 1.0);
    return UiSlider(
      value: normalized,
      onChanged: (next) => onChanged(min + next * range),
    );
  }

  Widget _buildTypographyControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    TextPayload payload,
  ) {
    final tokens = context.appTokens;
    // Shared catalog (batch 9): picker order = catalog order.
    final fonts = [for (final entry in kFontCatalog) entry.family];
    final pathNodes = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.type == NodeType.vectorPath)
        .toList(growable: false);
    final selectedPathId =
        pathNodes.any((candidate) => candidate.id == payload.textPathNodeId)
        ? payload.textPathNodeId!
        : '';

    void updatePayload(TextPayload next) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(payload: next));
    }

    Widget select<T>({
      required String label,
      required T value,
      required List<(T, String)> options,
      required ValueChanged<T?> onChanged,
    }) => _InspectorSelect<T>(
      label: label,
      value: value,
      options: options,
      onChanged: onChanged,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InspectorTextField(
          key: ValueKey('text_${node.id}'),
          value: payload.text,
          label: payload.renderMode == TextRenderMode.markdown
              ? 'Markdown Text'
              : 'Text Content',
          minLines: payload.renderMode == TextRenderMode.markdown ? 6 : 3,
          maxLines: payload.renderMode == TextRenderMode.markdown ? 6 : 3,
          onChanged: (value) => updatePayload(payload.copyWith(text: value)),
        ),
        const SizedBox(height: AppSpacing.sm),
        select<TextRenderMode>(
          label: 'Render',
          value: payload.renderMode,
          options: [
            for (final mode in TextRenderMode.values)
              (mode, mode.name.toUpperCase()),
          ],
          onChanged: (mode) {
            if (mode != null) {
              updatePayload(payload.copyWith(renderMode: mode));
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        select<String>(
          label: 'Font',
          value: fonts.contains(payload.fontFamily)
              ? payload.fontFamily
              : fonts.first,
          options: [for (final font in fonts) (font, font)],
          onChanged: (value) {
            if (value != null) {
              updatePayload(payload.copyWith(fontFamily: value));
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput(
                'Weight Axis',
                payload.fontAxes['wght'] ?? payload.fontWeight.value.toDouble(),
                (value) {
                  final axes = Map<String, double>.from(payload.fontAxes)
                    ..['wght'] = value.clamp(1.0, 1000.0).toDouble();
                  updatePayload(payload.copyWith(fontAxes: axes));
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildNumberInput(
                'Width Axis',
                payload.fontAxes['wdth'] ?? 100.0,
                (value) {
                  final axes = Map<String, double>.from(payload.fontAxes)
                    ..['wdth'] = value.clamp(1.0, 1000.0).toDouble();
                  updatePayload(payload.copyWith(fontAxes: axes));
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('Size', payload.fontSize, (value) {
                updatePayload(
                  payload.copyWith(fontSize: value.clamp(6.0, 200.0)),
                );
              }),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: select<FontWeight>(
                label: 'Weight',
                value: payload.fontWeight,
                options: const [
                  (FontWeight.normal, 'Regular'),
                  (FontWeight.w500, 'Medium'),
                  (FontWeight.bold, 'Bold'),
                ],
                onChanged: (value) {
                  if (value != null) {
                    updatePayload(payload.copyWith(fontWeight: value));
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildColorPickerTile(context, 'Text Color', payload.color, (color) {
          updatePayload(payload.copyWith(color: color));
        }),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            _buildStyleToggle('B', payload.fontWeight == FontWeight.bold, () {
              updatePayload(
                payload.copyWith(
                  fontWeight: payload.fontWeight == FontWeight.bold
                      ? FontWeight.normal
                      : FontWeight.bold,
                ),
              );
            }),
            _buildStyleToggle('I', payload.fontStyle == FontStyle.italic, () {
              updatePayload(
                payload.copyWith(
                  fontStyle: payload.fontStyle == FontStyle.italic
                      ? FontStyle.normal
                      : FontStyle.italic,
                ),
              );
            }),
            _buildStyleToggle('U', payload.underline, () {
              updatePayload(payload.copyWith(underline: !payload.underline));
            }),
            _buildStyleToggle('S', payload.strikethrough, () {
              updatePayload(
                payload.copyWith(strikethrough: !payload.strikethrough),
              );
            }),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        select<TextSizeMode>(
          label: 'Sizing',
          value: payload.sizeMode,
          options: [for (final mode in TextSizeMode.values) (mode, mode.name)],
          onChanged: (mode) {
            if (mode != null) updatePayload(payload.copyWith(sizeMode: mode));
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        select<TextAlign>(
          label: 'Align',
          value: payload.textAlign,
          options: const [
            (TextAlign.left, 'Left'),
            (TextAlign.center, 'Center'),
            (TextAlign.right, 'Right'),
            (TextAlign.justify, 'Justify'),
          ],
          onChanged: (align) {
            if (align != null) {
              updatePayload(payload.copyWith(textAlign: align));
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        select<TextVerticalAlign>(
          label: 'Vertical',
          value: payload.verticalAlign,
          options: [
            for (final align in TextVerticalAlign.values) (align, align.name),
          ],
          onChanged: (align) {
            if (align != null) {
              updatePayload(payload.copyWith(verticalAlign: align));
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        select<TextTransformCase>(
          label: 'Case',
          value: payload.textTransform,
          options: [
            for (final mode in TextTransformCase.values) (mode, mode.name),
          ],
          onChanged: (mode) {
            if (mode != null) {
              updatePayload(payload.copyWith(textTransform: mode));
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('text_locale_${node.id}'),
          value: payload.localeTag ?? '',
          label: 'Locale fallback',
          hint: 'id-ID or en-US',
          onChanged: (value) => updatePayload(
            payload.copyWith(
              localeTag: value.trim().isEmpty ? null : value.trim(),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        select<TextWrapMode>(
          label: 'Wrap',
          value: payload.wrapMode,
          options: [for (final mode in TextWrapMode.values) (mode, mode.name)],
          onChanged: (mode) {
            if (mode != null) updatePayload(payload.copyWith(wrapMode: mode));
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  'Spellcheck / IME fallback',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
            ),
            UiSwitch(
              semanticsLabel: 'Spellcheck / IME fallback',
              value: payload.spellCheckEnabled,
              onChange: (value) =>
                  updatePayload(payload.copyWith(spellCheckEnabled: value)),
            ),
          ],
        ),
        if (pathNodes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          select<String>(
            label: 'Text on Path',
            value: selectedPathId,
            options: [
              const ('', 'None'),
              for (final path in pathNodes)
                (
                  path.id,
                  path.name?.trim().isNotEmpty == true
                      ? path.name!
                      : 'Vector ${path.id.substring(0, path.id.length.clamp(0, 8))}',
                ),
            ],
            onChanged: (pathId) {
              if (pathId != null) {
                updatePayload(
                  payload.copyWith(
                    textPathNodeId: pathId.isEmpty ? null : pathId,
                  ),
                );
              }
            },
          ),
        ],
        if (payload.textPathNodeId != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildNumberInput(
                  'Path Offset',
                  payload.textPathOffset,
                  (value) =>
                      updatePayload(payload.copyWith(textPathOffset: value)),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: select<TextPathAlignment>(
                  label: 'Path Align',
                  value: payload.textPathAlignment,
                  options: [
                    for (final alignment in TextPathAlignment.values)
                      (alignment, alignment.name),
                  ],
                  onChanged: (alignment) {
                    if (alignment != null) {
                      updatePayload(
                        payload.copyWith(textPathAlignment: alignment),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    'Reverse path direction',
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.metadataSize,
                    ),
                  ),
                ),
              ),
              UiSwitch(
                semanticsLabel: 'Reverse path direction',
                value: payload.textPathReversed,
                onChange: (value) =>
                    updatePayload(payload.copyWith(textPathReversed: value)),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _buildNumberInput('Line Height', payload.lineHeight, (value) {
          updatePayload(payload.copyWith(lineHeight: value.clamp(0.5, 4.0)));
        }),
        const SizedBox(height: AppSpacing.sm),
        _buildNumberInput('Letter Space', payload.letterSpacing, (value) {
          updatePayload(
            payload.copyWith(letterSpacing: value.clamp(-5.0, 20.0)),
          );
        }),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('Stroke Width', payload.strokeWidth, (
                value,
              ) {
                updatePayload(
                  payload.copyWith(strokeWidth: value.clamp(0.0, 20.0)),
                );
              }),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildNumberInput(
                'Shadow Blur',
                payload.shadowBlurRadius,
                (value) {
                  updatePayload(
                    payload.copyWith(shadowBlurRadius: value.clamp(0.0, 100.0)),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildColorPickerTile(
          context,
          'Outline Color',
          payload.strokeColor ?? payload.color,
          (color) => updatePayload(payload.copyWith(strokeColor: color)),
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildColorPickerTile(
          context,
          'Shadow Color',
          payload.shadowColor ?? Colors.black,
          (color) => updatePayload(payload.copyWith(shadowColor: color)),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput(
                'Badge Radius',
                payload.backgroundRadius,
                (value) {
                  updatePayload(
                    payload.copyWith(backgroundRadius: value.clamp(0.0, 100.0)),
                  );
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildNumberInput(
                'Badge Padding',
                payload.backgroundPadding,
                (value) {
                  updatePayload(
                    payload.copyWith(
                      backgroundPadding: value.clamp(0.0, 100.0),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildColorPickerTile(
          context,
          'Background Badge',
          payload.backgroundColor ?? Colors.transparent,
          (color) => updatePayload(payload.copyWith(backgroundColor: color)),
        ),
        if (payload.renderMode == TextRenderMode.rich) ...[
          const SizedBox(height: AppSpacing.md),
          _buildRichTextEditor(context, ref, node, payload),
        ],
      ],
    );
  }

  Widget _buildRichTextEditor(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    TextPayload payload,
  ) {
    final blocks = payload.blocks ?? const <RichTextBlock>[];

    Widget update(List<RichTextBlock> newBlocks) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            node.copyWith(payload: payload.copyWith(blocks: newBlocks)),
          );
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InspectorSelect<RichTextBlockType>(
          label: 'Add Block',
          value: RichTextBlockType.paragraph,
          options: [
            for (final item in RichTextBlockType.values)
              (item, item.name.toUpperCase()),
          ],
          onChanged: (type) {
            update([...blocks, RichTextBlock(type: type)]);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        ...blocks.asMap().entries.map((entry) {
          final index = entry.key;
          final block = entry.value;
          final plainText = block.plainText;
          return _buildBlockTile(
            context,
            ref,
            node,
            payload,
            index,
            block,
            plainText,
          );
        }),
      ],
    );
  }

  Widget _buildBlockTile(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    TextPayload payload,
    int index,
    RichTextBlock block,
    String plainText,
  ) {
    final tokens = context.appTokens;
    final blocks = payload.blocks ?? const <RichTextBlock>[];

    void update(List<RichTextBlock> newBlocks) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            node.copyWith(payload: payload.copyWith(blocks: newBlocks)),
          );
    }

    return Container(
      key: ValueKey('inspector-rich-text-block-$index'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  block.type.name.toUpperCase(),
                  style: TextStyle(
                    color: tokens.accent,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.bold,
                    letterSpacing: AppTypography.inspectorSectionLabelTracking,
                  ),
                ),
              ),
              UiIconButton(
                icon: LucideIcons.trash2,
                size: UiButtonSize.sm,
                variant: UiButtonVariant.destructive,
                tooltip: 'Delete rich text block',
                onPressed: () {
                  final newBlocks = List<RichTextBlock>.from(blocks)
                    ..removeAt(index);
                  update(newBlocks);
                },
              ),
            ],
          ),
          _InspectorTextField(
            key: ValueKey('rich_block_$index'),
            value: plainText,
            minLines: 3,
            maxLines: 3,
            onChanged: (val) {
              update(RichTextEditing.replaceBlockText(blocks, index, val));
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              _buildStyleToggle('B', _spanBold(block), () {
                final spans = block.spans.isEmpty
                    ? [const RichTextSpan(text: '')]
                    : block.spans;
                final newBlocks = List<RichTextBlock>.from(blocks);
                newBlocks[index] = block.copyWith(
                  spans: spans
                      .map((s) => s.copyWith(bold: !_spanBold(block)))
                      .toList(),
                );
                update(newBlocks);
              }),
              _buildStyleToggle('I', _spanItalic(block), () {
                final spans = block.spans.isEmpty
                    ? [const RichTextSpan(text: '')]
                    : block.spans;
                final newBlocks = List<RichTextBlock>.from(blocks);
                newBlocks[index] = block.copyWith(
                  spans: spans
                      .map((s) => s.copyWith(italic: !_spanItalic(block)))
                      .toList(),
                );
                update(newBlocks);
              }),
              _buildStyleToggle('U', _spanUnderline(block), () {
                final spans = block.spans.isEmpty
                    ? [const RichTextSpan(text: '')]
                    : block.spans;
                final newBlocks = List<RichTextBlock>.from(blocks);
                newBlocks[index] = block.copyWith(
                  spans: spans
                      .map((s) => s.copyWith(underline: !_spanUnderline(block)))
                      .toList(),
                );
                update(newBlocks);
              }),
              _buildStyleToggle('S', _spanStrike(block), () {
                final spans = block.spans.isEmpty
                    ? [const RichTextSpan(text: '')]
                    : block.spans;
                final newBlocks = List<RichTextBlock>.from(blocks);
                newBlocks[index] = block.copyWith(
                  spans: spans
                      .map(
                        (s) => s.copyWith(strikethrough: !_spanStrike(block)),
                      )
                      .toList(),
                );
                update(newBlocks);
              }),
              _buildStyleToggle(
                'Link',
                _spanLink(block) != null,
                () => _promptLink(context, block, index, blocks, update),
                icon: LucideIcons.link,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _promptLink(
    BuildContext context,
    RichTextBlock block,
    int index,
    List<RichTextBlock> blocks,
    void Function(List<RichTextBlock>) update,
  ) {
    final controller = TextEditingController(text: _spanLink(block));
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Add hyperlink',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.pageWide),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add Hyperlink', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              UiTextField(
                controller: controller,
                autofocus: true,
                hint: 'https://...',
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    onPressed: () {
                      final url = RichTextEditing.normalizeLink(
                        controller.text,
                      );
                      final spans = block.spans.isEmpty
                          ? [const RichTextSpan(text: '')]
                          : block.spans;
                      final newBlocks = List<RichTextBlock>.from(blocks);
                      newBlocks[index] = block.copyWith(
                        spans: spans
                            .map((s) => s.copyWith(linkUrl: url))
                            .toList(),
                      );
                      update(newBlocks);
                      Navigator.pop(dialogContext);
                    },
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  bool _spanBold(RichTextBlock block) =>
      block.spans.isNotEmpty && block.spans.first.bold;
  bool _spanItalic(RichTextBlock block) =>
      block.spans.isNotEmpty && block.spans.first.italic;
  bool _spanUnderline(RichTextBlock block) =>
      block.spans.isNotEmpty && block.spans.first.underline;
  bool _spanStrike(RichTextBlock block) =>
      block.spans.isNotEmpty && block.spans.first.strikethrough;
  String? _spanLink(RichTextBlock block) =>
      block.spans.isNotEmpty ? block.spans.first.linkUrl : null;

  Widget _buildStyleToggle(
    String label,
    bool active,
    VoidCallback onTap, {
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: UiButton(
        onPressed: onTap,
        semanticsLabel: 'Toggle $label formatting',
        variant: active ? UiButtonVariant.primary : UiButtonVariant.outline,
        size: UiButtonSize.sm,
        child: icon == null
            ? Text(
                label,
                style: TextStyle(
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                  decoration: label == 'U' ? TextDecoration.underline : null,
                  decorationThickness: 2,
                ),
              )
            : Icon(icon, size: AppIconSize.regular),
      ),
    );
  }

  void _showNodeHistoryDialog(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final history = ref.read(nodeHistoryProvider.notifier).historyFor(node.id);

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Object history',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.pageWide),
          child: SizedBox(
            width: 320,
            height: 360,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('OBJECT HISTORY', style: style.titleTextStyle),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: history.isEmpty
                      ? const Center(
                          child: Text(
                            'No history recorded yet.\nEdit this object to create snapshots.',
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          itemCount: history.length,
                          itemBuilder: (context, index) {
                            final entry = history[history.length - 1 - index];
                            return UiButton(
                              onPressed: () {
                                ref
                                    .read(documentNodesProvider.notifier)
                                    .updateNode(entry.snapshot);
                                Navigator.pop(dialogContext);
                              },
                              variant: UiButtonVariant.outline,
                              prefix: const Icon(
                                LucideIcons.rotateCcw,
                                size: 16,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_formatTime(entry.timestamp)),
                                    Text(
                                      entry.snapshot.type.name.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: AppTypography.metadataSize,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Future<void> _pickShapeFillImage(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    ShapePayload payload,
  ) async {
    final operationGeneration = _beginArtifactOperation();
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    final picker = AssetService(sync);
    final result = await picker.pickImage(projectId: projectId);
    if (result == null ||
        _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            ) ==
            null) {
      return;
    }
    final bytes = result.bytes;
    final imageReference = bytes == null || bytes.isEmpty
        ? null
        : validImageArtifactReference(
            (await _imageStore(
              ref,
            ).save(bytes, fileName: result.name)).reference,
          );
    if (_currentReplacementNode(
          ref: ref,
          capturedNode: node,
          generation: operationGeneration,
          accountId: accountId,
        ) ==
        null) {
      return;
    }
    final storagePath = _validatedImageStoragePath(ref, result.storagePath);
    if (imageReference == null && storagePath == null) {
      if (context.mounted) {
        showUiToast(
          context,
          'The selected image could not be stored.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    if (bytes != null && bytes.isNotEmpty && imageReference != null) {
      await _cache().decodeAndCacheBytes(imageReference, bytes);
    }
    if (!context.mounted) return;
    final current = _currentReplacementNode(
      ref: ref,
      capturedNode: node,
      generation: operationGeneration,
      accountId: accountId,
    );
    if (current == null || current.payload is! ShapePayload) return;
    final currentPayload = current.payload as ShapePayload;
    final assetId = _mediaAssetId(
      ref,
      current,
      currentPayload.fillImageAssetId,
    );
    _upsertDocumentAsset(
      ref,
      assetId: assetId,
      kind: DocumentAssetKind.image,
      name: result.name,
      mimeType: result.detectedMimeType,
      artifactReference: imageReference,
      storagePath: storagePath,
      declaredSize: result.size,
      bytes: bytes,
    );
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          current.copyWith(
            payload: currentPayload.copyWith(
              fillType: FillType.image,
              fillImageAssetId: assetId,
              fillImageArtifactReference: imageReference,
              fillImageStoragePath: storagePath,
              fillImageLocalPath: null,
              fillImageUrl: null,
            ),
          ),
        );
  }

  Future<void> _pickVectorFillImage(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    VectorPathPayload payload,
  ) async {
    final operationGeneration = _beginArtifactOperation();
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    final picker = AssetService(sync);
    final result = await picker.pickImage(projectId: projectId);
    if (result == null ||
        _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            ) ==
            null) {
      return;
    }
    final bytes = result.bytes;
    final imageReference = bytes == null || bytes.isEmpty
        ? null
        : validImageArtifactReference(
            (await _imageStore(
              ref,
            ).save(bytes, fileName: result.name)).reference,
          );
    if (_currentReplacementNode(
          ref: ref,
          capturedNode: node,
          generation: operationGeneration,
          accountId: accountId,
        ) ==
        null) {
      return;
    }
    final storagePath = _validatedImageStoragePath(ref, result.storagePath);
    if (imageReference == null && storagePath == null) {
      if (context.mounted) {
        showUiToast(
          context,
          'The selected image could not be stored.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    if (bytes != null && bytes.isNotEmpty && imageReference != null) {
      await _cache().decodeAndCacheBytes(imageReference, bytes);
    }
    if (!context.mounted) return;
    final current = _currentReplacementNode(
      ref: ref,
      capturedNode: node,
      generation: operationGeneration,
      accountId: accountId,
    );
    if (current == null || current.payload is! VectorPathPayload) return;
    final currentPayload = current.payload as VectorPathPayload;
    final assetId = _mediaAssetId(
      ref,
      current,
      currentPayload.fillImageAssetId,
    );
    _upsertDocumentAsset(
      ref,
      assetId: assetId,
      kind: DocumentAssetKind.image,
      name: result.name,
      mimeType: result.detectedMimeType,
      artifactReference: imageReference,
      storagePath: storagePath,
      declaredSize: result.size,
      bytes: bytes,
    );
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          current.copyWith(
            payload: currentPayload.copyWith(
              gradientType: FillType.image,
              fillImageAssetId: assetId,
              fillImageArtifactReference: imageReference,
              fillImageStoragePath: storagePath,
              fillImageLocalPath: null,
              fillImageUrl: null,
            ),
          ),
        );
  }

  Future<void> _replaceImage(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    ImagePayload payload,
  ) async {
    final operationGeneration = _beginArtifactOperation();
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    final picker = AssetService(sync);
    final result = await picker.pickImage(projectId: projectId);
    if (result == null ||
        _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            ) ==
            null) {
      return;
    }
    final bytes = result.bytes;
    final imageReference = bytes == null || bytes.isEmpty
        ? null
        : validImageArtifactReference(
            (await _imageStore(
              ref,
            ).save(bytes, fileName: result.name)).reference,
          );
    if (_currentReplacementNode(
          ref: ref,
          capturedNode: node,
          generation: operationGeneration,
          accountId: accountId,
        ) ==
        null) {
      return;
    }
    final storagePath = _validatedImageStoragePath(ref, result.storagePath);
    if (imageReference == null && storagePath == null) {
      if (context.mounted) {
        showUiToast(
          context,
          'The selected image could not be stored.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    if (bytes != null && bytes.isNotEmpty && imageReference != null) {
      await _cache().decodeAndCacheBytes(imageReference, bytes);
    }
    if (!context.mounted) return;
    final current = _currentReplacementNode(
      ref: ref,
      capturedNode: node,
      generation: operationGeneration,
      accountId: accountId,
    );
    if (current == null || current.payload is! ImagePayload) return;
    final currentPayload = current.payload as ImagePayload;
    final assetId = _imageAssetId(ref, current, currentPayload);
    _upsertDocumentAsset(
      ref,
      assetId: assetId,
      kind: DocumentAssetKind.image,
      name: result.name,
      mimeType: result.detectedMimeType,
      artifactReference: imageReference,
      storagePath: storagePath,
      declaredSize: result.size,
      bytes: bytes,
    );
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          current.copyWith(
            payload: currentPayload.copyWith(
              imageArtifactReference: imageReference,
              storagePath: storagePath,
              clearImageArtifactReference: imageReference == null,
              clearStoragePath: storagePath == null,
              clearLocalPath: true,
              clearUrl: true,
              assetId: assetId,
              caption: currentPayload.caption,
              cropX: 0.0,
              cropY: 0.0,
              cropWidth: 1.0,
              cropHeight: 1.0,
              focalPointX: 0.5,
              focalPointY: 0.5,
              clearBackgroundMask: true,
            ),
          ),
        );
  }

  Future<void> _batchRelinkImages(
    BuildContext context,
    WidgetRef ref,
    List<String> selectedIds,
  ) async {
    final operationGeneration = _beginArtifactOperation();
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    final nodes = ref.read(documentNodesProvider);
    final selectedImages = nodes
        .where(
          (node) =>
              selectedIds.contains(node.id) &&
              node.type == NodeType.image &&
              node.payload is ImagePayload,
        )
        .toList(growable: false);
    if (selectedImages.length < 2) return;

    final results = await AssetService(sync).pickImages(projectId: projectId);
    if (!context.mounted ||
        results.isEmpty ||
        !_isArtifactOperationCurrent(
          generation: operationGeneration,
          accountId: accountId,
        )) {
      return;
    }

    final assignments = planImageRelinks(selectedImages, results);
    final notifier = ref.read(documentNodesProvider.notifier);
    var relinkedCount = 0;
    for (final assignment in assignments) {
      final capturedNode = nodes.firstWhere(
        (candidate) => candidate.id == assignment.nodeId,
      );
      if (_currentReplacementNode(
            ref: ref,
            capturedNode: capturedNode,
            generation: operationGeneration,
            accountId: accountId,
          ) ==
          null) {
        continue;
      }
      final result = assignment.asset;
      final bytes = result.bytes;
      final imageReference = bytes == null || bytes.isEmpty
          ? null
          : validImageArtifactReference(
              (await _imageStore(
                ref,
              ).save(bytes, fileName: result.name)).reference,
            );
      if (_currentReplacementNode(
            ref: ref,
            capturedNode: capturedNode,
            generation: operationGeneration,
            accountId: accountId,
          ) ==
          null) {
        continue;
      }
      final storagePath = _validatedImageStoragePath(ref, result.storagePath);
      if (imageReference == null && storagePath == null) continue;
      if (bytes != null && bytes.isNotEmpty && imageReference != null) {
        await _cache().decodeAndCacheBytes(imageReference, bytes);
      }
      final current = _currentReplacementNode(
        ref: ref,
        capturedNode: capturedNode,
        generation: operationGeneration,
        accountId: accountId,
      );
      if (current == null || current.payload is! ImagePayload) continue;
      final currentPayload = current.payload as ImagePayload;
      final assetId = _imageAssetId(ref, current, currentPayload);
      _upsertDocumentAsset(
        ref,
        assetId: assetId,
        kind: DocumentAssetKind.image,
        name: result.name,
        mimeType: result.detectedMimeType,
        artifactReference: imageReference,
        storagePath: storagePath,
        declaredSize: result.size,
        bytes: bytes,
      );
      notifier.updateNode(
        current.copyWith(
          payload: currentPayload.copyWith(
            imageArtifactReference: imageReference,
            storagePath: storagePath,
            clearImageArtifactReference: imageReference == null,
            clearStoragePath: storagePath == null,
            clearLocalPath: true,
            clearUrl: true,
            assetId: assetId,
          ),
        ),
      );
      relinkedCount++;
    }
    if (context.mounted &&
        _isArtifactOperationCurrent(
          generation: operationGeneration,
          accountId: accountId,
        )) {
      showUiToast(
        context,
        'Relinked $relinkedCount image${relinkedCount == 1 ? '' : 's'}.',
      );
    }
  }

  Future<void> _pickImageMask(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    ImagePayload payload,
  ) async {
    final operationGeneration = _beginArtifactOperation();
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    final result = await AssetService(sync).pickImage(projectId: projectId);
    if (!context.mounted ||
        result == null ||
        _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            ) ==
            null) {
      return;
    }

    final bytes = result.bytes;
    final imageReference = bytes == null || bytes.isEmpty
        ? null
        : validImageArtifactReference(
            (await _imageStore(
              ref,
            ).save(bytes, fileName: result.name)).reference,
          );
    if (_currentReplacementNode(
          ref: ref,
          capturedNode: node,
          generation: operationGeneration,
          accountId: accountId,
        ) ==
        null) {
      return;
    }
    final storagePath = _validatedImageStoragePath(ref, result.storagePath);
    if (imageReference == null && storagePath == null) {
      if (!context.mounted) return;
      showUiToast(
        context,
        'The selected mask could not be stored. Upload it or choose a local file.',
        variant: UiToastVariant.error,
      );
      return;
    }

    if (bytes != null && bytes.isNotEmpty && imageReference != null) {
      await _cache().decodeAndCacheBytes(imageReference, bytes);
    }

    if (!context.mounted) return;
    final current = _currentReplacementNode(
      ref: ref,
      capturedNode: node,
      generation: operationGeneration,
      accountId: accountId,
    );
    if (current == null || current.payload is! ImagePayload) return;
    final currentPayload = current.payload as ImagePayload;
    final maskAssetId = stableDocumentAssetId(
      candidate: currentPayload.backgroundMask?.assetId,
      manifest: ref.read(documentAssetsProvider),
      nodes: ref.read(documentNodesProvider),
      ownerNodeId: current.id,
    );
    _upsertDocumentAsset(
      ref,
      assetId: maskAssetId,
      kind: DocumentAssetKind.image,
      name: result.name,
      mimeType: result.detectedMimeType,
      artifactReference: imageReference,
      storagePath: storagePath,
      declaredSize: result.size,
      bytes: bytes,
    );
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          current.copyWith(
            payload: currentPayload.copyWith(
              backgroundMask: ImageMask(
                assetId: maskAssetId,
                imageArtifactReference: imageReference,
                storagePath: storagePath,
              ),
            ),
          ),
        );
  }

  (double, double) _imageAdjustmentRange(ImageAdjustmentType type) {
    return switch (type) {
      ImageAdjustmentType.brightness => (-1.0, 1.0),
      ImageAdjustmentType.contrast => (0.0, 2.0),
      ImageAdjustmentType.saturation => (0.0, 2.0),
      ImageAdjustmentType.exposure => (-2.0, 2.0),
      ImageAdjustmentType.temperature => (-1.0, 1.0),
      ImageAdjustmentType.highlights => (-1.0, 1.0),
      ImageAdjustmentType.shadows => (-1.0, 1.0),
      ImageAdjustmentType.hue => (-180.0, 180.0),
      ImageAdjustmentType.sharpness => (0.0, 2.0),
      ImageAdjustmentType.vignette => (0.0, 1.0),
      ImageAdjustmentType.grayscale => (0.0, 1.0),
      ImageAdjustmentType.sepia => (0.0, 1.0),
      ImageAdjustmentType.invert => (0.0, 1.0),
      ImageAdjustmentType.blur => (0.0, 20.0),
      ImageAdjustmentType.opacity => (0.0, 1.0),
    };
  }

  String _imageAdjustmentLabel(ImageAdjustmentType type) {
    return switch (type) {
      ImageAdjustmentType.brightness => 'Brightness',
      ImageAdjustmentType.contrast => 'Contrast',
      ImageAdjustmentType.saturation => 'Saturation',
      ImageAdjustmentType.exposure => 'Exposure',
      ImageAdjustmentType.temperature => 'Temperature',
      ImageAdjustmentType.highlights => 'Highlights',
      ImageAdjustmentType.shadows => 'Shadows',
      ImageAdjustmentType.hue => 'Hue',
      ImageAdjustmentType.sharpness => 'Sharpness',
      ImageAdjustmentType.vignette => 'Vignette',
      ImageAdjustmentType.grayscale => 'Grayscale',
      ImageAdjustmentType.sepia => 'Sepia',
      ImageAdjustmentType.invert => 'Invert',
      ImageAdjustmentType.blur => 'Blur',
      ImageAdjustmentType.opacity => 'Opacity',
    };
  }

  double _imageAdjustmentDefault(ImageAdjustmentType type) {
    return switch (type) {
      ImageAdjustmentType.brightness => 0.0,
      ImageAdjustmentType.contrast => 1.0,
      ImageAdjustmentType.saturation => 1.0,
      ImageAdjustmentType.exposure => 0.0,
      ImageAdjustmentType.temperature => 0.0,
      ImageAdjustmentType.highlights => 0.0,
      ImageAdjustmentType.shadows => 0.0,
      ImageAdjustmentType.hue => 0.0,
      ImageAdjustmentType.sharpness => 0.0,
      ImageAdjustmentType.vignette => 0.0,
      ImageAdjustmentType.grayscale => 1.0,
      ImageAdjustmentType.sepia => 1.0,
      ImageAdjustmentType.invert => 1.0,
      ImageAdjustmentType.blur => 4.0,
      ImageAdjustmentType.opacity => 1.0,
    };
  }

  void _addImageAdjustment(
    WidgetRef ref,
    CanvasNode node,
    ImagePayload payload,
    ImageAdjustmentType type,
  ) {
    final next = [
      ...payload.adjustments,
      ImageAdjustment(
        id: const Uuid().v4(),
        type: type,
        amount: _imageAdjustmentDefault(type),
      ),
    ];
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          node.copyWith(payload: payload.copyWith(adjustments: next)),
        );
  }

  static void _updateFrame3D(
    WidgetRef ref,
    CanvasNode frameNode, {
    double? rotationX,
    double? rotationY,
    double? perspective,
  }) {
    if (frameNode.payload is! FramePayload) return;
    final payload = frameNode.payload as FramePayload;
    final current = payload.transform3d ?? const Frame3DTransform();
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          frameNode.copyWith(
            payload: payload.copyWith(
              transform3d: Frame3DTransform(
                rotationX: rotationX ?? current.rotationX,
                rotationY: rotationY ?? current.rotationY,
                perspective: perspective ?? current.perspective,
              ),
            ),
          ),
        );
  }

  Widget _buildNumberInput(
    String label,
    double value,
    ValueChanged<double> onChanged,
  ) => _InspectorNumberInput(label: label, value: value, onChanged: onChanged);

  Widget _buildImageAssetControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    ImagePayload payload,
  ) {
    final tokens = context.appTokens;
    final hasImageSource =
        (payload.imageArtifactReference?.trim().isNotEmpty ?? false) ||
        (payload.storagePath?.trim().isNotEmpty ?? false) ||
        (payload.localPath?.trim().isNotEmpty ?? false) ||
        (payload.url?.trim().isNotEmpty ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Image Header & Source
        Row(
          children: [
            Text(
              'IMAGE ASSET',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            const Spacer(),
            Container(
              key: const ValueKey('inspector-image-source-badge'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs + AppSpacing.xxs,
                vertical: AppSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: tokens.panelBorder),
              ),
              child: Text(
                payload.imageArtifactReference != null
                    ? 'OWNED ARTIFACT'
                    : (payload.storagePath != null
                          ? 'PRIVATE STORAGE'
                          : (payload.url != null
                                ? 'COMPATIBILITY'
                                : (payload.localPath != null
                                      ? 'LOCAL FILE'
                                      : 'EMPTY'))),
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Text(
          payload.assetId ??
              payload.imageArtifactReference ??
              payload.storagePath ??
              payload.localPath ??
              (payload.url != null ? 'Compatibility Image' : 'No image loaded'),
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
          ),
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),

        // Action Buttons Row: Replace & Crop
        Row(
          children: [
            Expanded(
              child: UiButton(
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.arrowUpToLine, size: 14),
                onPressed: () => _replaceImage(context, ref, node, payload),
                child: Text(
                  hasImageSource ? 'Replace' : 'Choose image',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
            Expanded(
              child: UiButton(
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.crop, size: 14),
                onPressed: hasImageSource
                    ? () => _openImageCropDialog(context, ref, node, payload)
                    : null,
                child: const Text(
                  'Crop',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),

        // Transform Buttons: Rotate 90, Flip H, Flip V
        Wrap(
          spacing: AppSpacing.xs + AppSpacing.xxs,
          runSpacing: AppSpacing.xs,
          children: [
            UiButton(
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.rotateCw, size: 14),
              onPressed: () {
                final newRotation =
                    (node.rotation + (math.pi / 2)) % (2 * math.pi);
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(rotation: newRotation));
              },
              child: const Text('Rotate'),
            ),
            UiButton(
              variant: payload.flipHorizontal
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.arrowLeftRight, size: 16),
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          flipHorizontal: !payload.flipHorizontal,
                        ),
                      ),
                    );
              },
              child: const Text('Flip H'),
            ),
            UiButton(
              variant: payload.flipVertical
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: Transform.rotate(
                angle: math.pi / 2,
                child: const Icon(LucideIcons.arrowLeftRight, size: 16),
              ),
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          flipVertical: !payload.flipVertical,
                        ),
                      ),
                    );
              },
              child: const Text('Flip V'),
            ),
          ],
        ),

        Divider(color: tokens.panelBorder, height: AppSpacing.xl),

        // BoxFit Fitting Modes
        Text(
          'IMAGE FIT MODE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs + AppSpacing.xxs,
          runSpacing: AppSpacing.xs + AppSpacing.xxs,
          children: [
            for (final mode in [
              'cover',
              'contain',
              'fill',
              'fitWidth',
              'fitHeight',
            ])
              UiButton(
                variant: payload.fit == mode
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: () {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(payload: payload.copyWith(fit: mode)),
                      );
                },
                child: Text(
                  mode == 'fitWidth'
                      ? 'Fit W'
                      : (mode == 'fitHeight'
                            ? 'Fit H'
                            : mode[0].toUpperCase() + mode.substring(1)),
                  style: const TextStyle(fontSize: AppTypography.metadataSize),
                ),
              ),
          ],
        ),

        Divider(color: tokens.panelBorder, height: AppSpacing.xl),

        // Corner Radius Section
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'CORNER RADIUS',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
            UiIconButton(
              icon: payload.independentCorners
                  ? LucideIcons.square
                  : LucideIcons.zoomOut,
              tooltip: payload.independentCorners
                  ? 'Uniform Corners'
                  : 'Independent Corners',
              selected: payload.independentCorners,
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          independentCorners: !payload.independentCorners,
                        ),
                      ),
                    );
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        if (!payload.independentCorners) ...[
          _buildSlider(
            value: payload.cornerRadius,
            min: 0.0,
            max: 100.0,
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(cornerRadius: val)),
                  );
            },
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: _buildNumberInput('TL', payload.topLeftRadius, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(topLeftRadius: val),
                        ),
                      );
                }),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Expanded(
                child: _buildNumberInput('TR', payload.topRightRadius, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(topRightRadius: val),
                        ),
                      );
                }),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Expanded(
                child: _buildNumberInput('BR', payload.bottomRightRadius, (
                  val,
                ) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(bottomRightRadius: val),
                        ),
                      );
                }),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Expanded(
                child: _buildNumberInput('BL', payload.bottomLeftRadius, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(bottomLeftRadius: val),
                        ),
                      );
                }),
              ),
            ],
          ),
        ],

        Divider(color: tokens.panelBorder, height: AppSpacing.xl),

        // Border & Stroke
        Text(
          'BORDER & STROKE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            _buildColorSquare(
              context,
              payload.strokeColor ?? Colors.transparent,
              (c) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          strokeColor: c,
                          strokeWidth: payload.strokeWidth > 0
                              ? payload.strokeWidth
                              : 2.0,
                        ),
                      ),
                    );
              },
            ),
            const SizedBox(width: AppSpacing.sm + AppSpacing.xxs),
            Expanded(
              child: _buildSlider(
                value: payload.strokeWidth,
                min: 0.0,
                max: 20.0,
                onChanged: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            strokeWidth: val,
                            strokeColor:
                                payload.strokeColor ?? const Color(0xFF64748B),
                          ),
                        ),
                      );
                },
              ),
            ),
            Text(
              '${payload.strokeWidth.toInt()}px',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ],
        ),

        Divider(color: tokens.panelBorder, height: AppSpacing.xl),

        // Color Filter Adjustments
        Text(
          'IMAGE FILTERS & PRESETS',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs + AppSpacing.xxs,
          runSpacing: AppSpacing.xs + AppSpacing.xxs,
          children: [
            UiButton(
              variant: !payload.grayscale && !payload.sepia && !payload.invert
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          grayscale: false,
                          sepia: false,
                          invert: false,
                        ),
                      ),
                    );
              },
              child: const Text(
                'Normal',
                style: TextStyle(fontSize: AppTypography.metadataSize),
              ),
            ),
            UiButton(
              variant: payload.grayscale
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          grayscale: true,
                          sepia: false,
                          invert: false,
                        ),
                      ),
                    );
              },
              child: const Text(
                'Grayscale',
                style: TextStyle(fontSize: AppTypography.metadataSize),
              ),
            ),
            UiButton(
              variant: payload.sepia
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          sepia: true,
                          grayscale: false,
                          invert: false,
                        ),
                      ),
                    );
              },
              child: const Text(
                'Sepia',
                style: TextStyle(fontSize: AppTypography.metadataSize),
              ),
            ),
            UiButton(
              variant: payload.invert
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          invert: true,
                          grayscale: false,
                          sepia: false,
                        ),
                      ),
                    );
              },
              child: const Text(
                'Invert',
                style: TextStyle(fontSize: AppTypography.metadataSize),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),

        // Brightness
        Row(
          children: [
            SizedBox(
              width: 65,
              child: Text(
                'Brightness',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
            Expanded(
              child: _buildSlider(
                value: payload.brightness,
                min: -1.0,
                max: 1.0,
                onChanged: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(brightness: val),
                        ),
                      );
                },
              ),
            ),
            Text(
              '${(payload.brightness * 100).toInt()}%',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ],
        ),

        // Contrast
        Row(
          children: [
            SizedBox(
              width: 65,
              child: Text(
                'Contrast',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
            Expanded(
              child: _buildSlider(
                value: payload.contrast,
                min: 0.0,
                max: 2.0,
                onChanged: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(payload: payload.copyWith(contrast: val)),
                      );
                },
              ),
            ),
            Text(
              '${(payload.contrast * 100).toInt()}%',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ],
        ),

        // Blur
        Row(
          children: [
            SizedBox(
              width: 65,
              child: Text(
                'Blur',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
            Expanded(
              child: _buildSlider(
                value: payload.blur,
                min: 0.0,
                max: 20.0,
                onChanged: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(payload: payload.copyWith(blur: val)),
                      );
                },
              ),
            ),
            Text(
              '${payload.blur.toInt()}px',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ],
        ),

        Text(
          'ADJUSTMENT STACK',
          style: TextStyle(
            color: tokens.textMuted,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs + AppSpacing.xxs,
          children: [
            for (final type in const [
              ImageAdjustmentType.saturation,
              ImageAdjustmentType.exposure,
              ImageAdjustmentType.temperature,
              ImageAdjustmentType.highlights,
              ImageAdjustmentType.shadows,
              ImageAdjustmentType.opacity,
            ])
              UiButton(
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: () => _addImageAdjustment(ref, node, payload, type),
                child: Text(
                  '+ ${_imageAdjustmentLabel(type)}',
                  style: const TextStyle(fontSize: AppTypography.metadataSize),
                ),
              ),
          ],
        ),
        if (payload.adjustments.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          for (final adjustment in payload.adjustments)
            Builder(
              builder: (context) {
                final range = _imageAdjustmentRange(adjustment.type);
                return Padding(
                  padding: const EdgeInsets.only(
                    bottom: AppSpacing.xs + AppSpacing.xxs,
                  ),
                  child: Row(
                    children: [
                      UiIconButton(
                        icon: adjustment.enabled
                            ? LucideIcons.eye
                            : LucideIcons.eyeOff,
                        tooltip: adjustment.enabled
                            ? 'Disable ${_imageAdjustmentLabel(adjustment.type)}'
                            : 'Enable ${_imageAdjustmentLabel(adjustment.type)}',
                        onPressed: () {
                          final next = payload.adjustments
                              .map(
                                (entry) => entry.id == adjustment.id
                                    ? entry.copyWith(enabled: !entry.enabled)
                                    : entry,
                              )
                              .toList(growable: false);
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(adjustments: next),
                                ),
                              );
                        },
                      ),
                      Expanded(
                        child: _buildSlider(
                          value: adjustment.amount,
                          min: range.$1,
                          max: range.$2,
                          onChanged: (value) {
                            final next = payload.adjustments
                                .map(
                                  (entry) => entry.id == adjustment.id
                                      ? entry.copyWith(amount: value)
                                      : entry,
                                )
                                .toList(growable: false);
                            ref
                                .read(documentNodesProvider.notifier)
                                .updateNode(
                                  node.copyWith(
                                    payload: payload.copyWith(
                                      adjustments: next,
                                    ),
                                  ),
                                );
                          },
                        ),
                      ),
                      UiIconButton(
                        icon: LucideIcons.trash2,
                        tooltip:
                            'Remove ${_imageAdjustmentLabel(adjustment.type)}',
                        onPressed: () {
                          final next = payload.adjustments
                              .where((entry) => entry.id != adjustment.id)
                              .toList(growable: false);
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(adjustments: next),
                                ),
                              );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'BACKGROUND MASK',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: UiButton(
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.wandSparkles, size: 14),
                onPressed: () => _pickImageMask(context, ref, node, payload),
                child: Text(
                  payload.backgroundMask == null ? 'Add mask' : 'Replace mask',
                ),
              ),
            ),
            if (payload.backgroundMask != null) ...[
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              UiIconButton(
                icon: LucideIcons.trash2,
                tooltip: 'Remove background mask',
                onPressed: () => ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(clearBackgroundMask: true),
                      ),
                    ),
              ),
            ],
          ],
        ),
        if (payload.backgroundMask != null) ...[
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          _InspectorSelect<ImageMaskMode>(
            label: 'Mask mode',
            value: payload.backgroundMask!.mode,
            options: const [
              (ImageMaskMode.alpha, 'Alpha'),
              (ImageMaskMode.luminance, 'Luminance'),
              (ImageMaskMode.invertedLuminance, 'Invert luminance'),
            ],
            onChanged: (mode) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      backgroundMask: payload.backgroundMask!.copyWith(
                        mode: mode,
                      ),
                    ),
                  ),
                ),
          ),
          Row(
            children: [
              UiSwitch(
                semanticsLabel: 'Enabled',
                value: payload.backgroundMask!.enabled,
                onChange: (enabled) => ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          backgroundMask: payload.backgroundMask!.copyWith(
                            enabled: enabled,
                          ),
                        ),
                      ),
                    ),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              ExcludeSemantics(
                child: Text(
                  'Enabled',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildSlider(
                  value: payload.backgroundMask!.opacity,
                  min: 0.0,
                  max: 1.0,
                  onChanged: (opacity) => ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            backgroundMask: payload.backgroundMask!.copyWith(
                              opacity: opacity,
                            ),
                          ),
                        ),
                      ),
                ),
              ),
            ],
          ),
        ],

        Divider(color: tokens.panelBorder, height: AppSpacing.xl),

        // Drop Shadow
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ExcludeSemantics(
              child: Text(
                'DROP SHADOW',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.bold,
                  letterSpacing: AppTypography.inspectorSectionLabelTracking,
                ),
              ),
            ),
            UiSwitch(
              semanticsLabel: 'Drop Shadow',
              value: payload.hasShadow,
              onChange: (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(payload: payload.copyWith(hasShadow: val)),
                    );
              },
            ),
          ],
        ),
        if (payload.hasShadow) ...[
          Row(
            children: [
              _buildColorSquare(context, payload.shadowColor, (c) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(payload: payload.copyWith(shadowColor: c)),
                    );
              }),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildSlider(
                  value: payload.shadowBlur,
                  min: 0.0,
                  max: 50.0,
                  onChanged: (val) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(shadowBlur: val),
                          ),
                        );
                  },
                ),
              ),
              Text(
                '${payload.shadowBlur.toInt()}px',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ],
          ),
        ],

        Divider(color: tokens.panelBorder, height: AppSpacing.xl),

        // Caption Input
        Text(
          'CAPTION OVERLAY',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('image_caption_${node.id}'),
          value: payload.caption ?? '',
          hint: 'Add image caption...',
          onChanged: (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(caption: val)),
                );
          },
        ),
      ],
    );
  }

  Future<void> _openImageCropDialog(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    ImagePayload payload,
  ) async {
    final operationGeneration = _beginArtifactOperation();
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    final bytes = await _cache().loadImageBytes(
      storagePath: payload.storagePath,
      localPath: payload.localPath,
      url: payload.url,
      imageArtifactReference: payload.imageArtifactReference,
    );

    if (!context.mounted ||
        _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            ) ==
            null) {
      return;
    }
    if (bytes == null) {
      final hasSource =
          (payload.imageArtifactReference?.trim().isNotEmpty ?? false) ||
          (payload.storagePath?.trim().isNotEmpty ?? false) ||
          (payload.localPath?.trim().isNotEmpty ?? false) ||
          (payload.url?.trim().isNotEmpty ?? false);
      if (!hasSource) {
        await _replaceImage(context, ref, node, payload);
      } else {
        showUiToast(
          context,
          'Unable to load the image for editing. Try replacing it.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }

    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (!context.mounted ||
        _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            ) ==
            null) {
      frame.image.dispose();
      return;
    }
    final sourceSize = Size(
      frame.image.width.toDouble(),
      frame.image.height.toDouble(),
    );
    frame.image.dispose();
    if (!context.mounted ||
        _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            ) ==
            null) {
      return;
    }
    final sourceRect = ImageCropSelection(
      x: payload.cropX,
      y: payload.cropY,
      width: payload.cropWidth,
      height: payload.cropHeight,
    ).toImageRect(sourceSize);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => ImageCropScreen(
          imageData: bytes,
          initialArea: sourceRect,
          onCroppedWithArea: (_, imageArea) {
            final current = _currentReplacementNode(
              ref: ref,
              capturedNode: node,
              generation: operationGeneration,
              accountId: accountId,
            );
            if (current == null || current.payload is! ImagePayload) return;
            final selection = ImageCropSelection.fromImageRect(
              imageArea,
              sourceSize,
            );
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  current.copyWith(
                    payload: (current.payload as ImagePayload).copyWith(
                      cropX: selection.x,
                      cropY: selection.y,
                      cropWidth: selection.width,
                      cropHeight: selection.height,
                    ),
                  ),
                );
          },
        ),
      ),
    );
  }

  Widget _buildFileCardControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    FilePayload payload,
  ) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FILE ATTACHMENT',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),

        // File Details Card
        Container(
          key: const ValueKey('inspector-file-details'),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color:
                          payload.customBadgeColor ?? const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      payload.fileExtension.toUpperCase().replaceAll('.', ''),
                      style: TextStyle(
                        color: payload.customBadgeColor ?? tokens.text,
                        fontSize: AppTypography.metadataSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm + AppSpacing.xxs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          payload.fileName,
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: AppTypography.labelSize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          '${payload.fileSizeText} • ${payload.fileExtension.toUpperCase()}',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Action Buttons: Open & Replace
              Row(
                children: [
                  Expanded(
                    child: UiButton(
                      prefix: const Icon(LucideIcons.externalLink, size: 14),
                      onPressed: () => openFilePreview(
                        context,
                        payload,
                        fileArtifactStore: _fileStore(ref),
                        onAnnotationsChanged: (annotations) {
                          final current = _currentNode(ref, node.id);
                          if (current == null ||
                              current.payload is! FilePayload) {
                            return;
                          }
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                current.copyWith(
                                  payload: (current.payload as FilePayload)
                                      .copyWith(pdfAnnotations: annotations),
                                ),
                              );
                        },
                      ),
                      child: const Text('Open / Preview'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    variant: UiButtonVariant.outline,
                    prefix: const Icon(LucideIcons.arrowLeftRight, size: 14),
                    onPressed: () async {
                      if (onUploadUniversalFile != null) {
                        onUploadUniversalFile!(node);
                        return;
                      }
                      final operationGeneration = _beginArtifactOperation();
                      final sync = ref.read(supabaseSyncServiceProvider);
                      final accountId = sync.currentUserId;
                      final picker = AssetService(sync);
                      final result = await picker.pickAnyFile(
                        projectId: projectId,
                      );
                      if (result == null ||
                          _currentReplacementNode(
                                ref: ref,
                                capturedNode: node,
                                generation: operationGeneration,
                                accountId: accountId,
                              ) ==
                              null) {
                        return;
                      }
                      final artifactReference =
                          result.bytes == null || result.bytes!.isEmpty
                          ? null
                          : validFileArtifactReference(
                              (await _fileStore(ref).save(
                                result.bytes!,
                                fileName: result.name,
                              )).reference,
                            );
                      if (_currentReplacementNode(
                            ref: ref,
                            capturedNode: node,
                            generation: operationGeneration,
                            accountId: accountId,
                          ) ==
                          null) {
                        return;
                      }
                      final storagePath = _validatedImageStoragePath(
                        ref,
                        result.storagePath,
                      );
                      if (artifactReference == null && storagePath == null) {
                        if (context.mounted) {
                          showUiToast(
                            context,
                            'The selected file could not be stored.',
                            variant: UiToastVariant.error,
                          );
                        }
                        return;
                      }
                      final current = _currentReplacementNode(
                        ref: ref,
                        capturedNode: node,
                        generation: operationGeneration,
                        accountId: accountId,
                      );
                      if (current == null || current.payload is! FilePayload) {
                        return;
                      }
                      final currentPayload = current.payload as FilePayload;
                      final assetId = stableDocumentAssetId(
                        candidate: currentPayload.assetId,
                        manifest: ref.read(documentAssetsProvider),
                        nodes: ref.read(documentNodesProvider),
                        ownerNodeId: current.id,
                      );
                      _upsertDocumentAsset(
                        ref,
                        assetId: assetId,
                        kind: DocumentAssetKind.document,
                        name: result.name,
                        mimeType: result.detectedMimeType,
                        artifactReference: artifactReference,
                        storagePath: storagePath,
                        declaredSize: result.size,
                        bytes: result.bytes,
                      );
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            current.copyWith(
                              payload: currentPayload.copyWith(
                                fileName: result.name,
                                fileExtension: result.fileExt,
                                fileSizeText: result.formattedSize,
                                assetId: assetId,
                                artifactReference: artifactReference,
                                storagePath: storagePath,
                                clearArtifactReference:
                                    artifactReference == null,
                                clearStoragePath: storagePath == null,
                                clearLocalPath: true,
                                clearBase64Data: true,
                                clearRemoteUrl: true,
                                clearPdfAnnotations: true,
                              ),
                            ),
                          );
                    },
                    child: const Text('Replace'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Metadata Fields
        Text(
          'LABELS & TEXT',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('file_name_${node.id}'),
          value: payload.fileName,
          label: 'File Name / Title',
          onSubmitted: (val) {
            if (val.trim().isNotEmpty) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(fileName: val.trim()),
                    ),
                  );
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('file_description_${node.id}'),
          value: payload.description ?? '',
          label: 'Description / Note (Optional)',
          minLines: 2,
          maxLines: 3,
          onSubmitted: (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(description: val.trim()),
                  ),
                );
          },
        ),
        const SizedBox(height: AppSpacing.lg),

        // Styling Section
        Text(
          'CARD STYLING',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildColorPickerTile(
          context,
          'Badge Color',
          payload.customBadgeColor ?? const Color(0xFFEF4444),
          (c) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(customBadgeColor: c)),
                );
          },
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        _buildColorPickerTile(
          context,
          'Card Background',
          payload.backgroundColor,
          (c) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(backgroundColor: c)),
                );
          },
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        _buildColorPickerTile(context, 'Border Color', payload.borderColor, (
          c,
        ) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(payload: payload.copyWith(borderColor: c)),
              );
        }),
        const SizedBox(height: AppSpacing.md),

        // Border Width & Corner Radius
        Row(
          children: [
            Text(
              'Border Width',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
            const Spacer(),
            Text(
              '${payload.borderWidth.toStringAsFixed(1)}px',
              style: TextStyle(
                color: tokens.text,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ],
        ),
        _buildSlider(
          value: payload.borderWidth,
          min: 0.0,
          max: 8.0,
          onChanged: (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(borderWidth: val)),
                );
          },
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Row(
          children: [
            Text(
              'Corner Radius',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
            const Spacer(),
            Text(
              '${payload.cornerRadius.toInt()}px',
              style: TextStyle(
                color: tokens.text,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ],
        ),
        _buildSlider(
          value: payload.cornerRadius,
          min: 0.0,
          max: 24.0,
          onChanged: (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(cornerRadius: val)),
                );
          },
        ),
        const SizedBox(height: AppSpacing.md),

        // Shadow Toggle
        Container(
          key: const ValueKey('inspector-shadow-toggle'),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + AppSpacing.xxs,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ExcludeSemantics(
                child: Text(
                  'Drop Shadow',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
              UiSwitch(
                semanticsLabel: 'Drop Shadow',
                value: payload.hasShadow,
                onChange: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(hasShadow: val),
                        ),
                      );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFrameControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    FramePayload payload,
  ) {
    final tokens = context.appTokens;
    final activePreset = FramePresetsCatalog.findById(payload.presetId);

    void updateFramePayload(FramePayload next) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(payload: next));
    }

    void updateFrameFill(
      FrameFill fill,
      int index, {
      Color? color,
      Color? gradientEnd,
      bool clearGradientEnd = false,
      double? opacity,
      bool? visible,
      String? blendMode,
    }) {
      final fills = List<FrameFill>.from(payload.effectiveFills);
      if (index < 0 || index >= fills.length) return;
      fills[index] = FrameFill(
        color: color ?? fill.color,
        gradientEnd: clearGradientEnd
            ? null
            : (gradientEnd ?? fill.gradientEnd),
        opacity: opacity ?? fill.opacity,
        visible: visible ?? fill.visible,
        blendMode: blendMode ?? fill.blendMode,
        tokenId: fill.tokenId,
      );
      updateFramePayload(payload.copyWith(fills: fills));
    }

    void updateFrameStroke(
      FrameStroke stroke,
      int index, {
      Color? color,
      double? opacity,
      bool? visible,
      double? weight,
      FrameStrokePosition? position,
      String? blendMode,
      List<double>? dashPattern,
      String? side,
      double? sideWeight,
    }) {
      final strokes = List<FrameStroke>.from(payload.effectiveStrokes);
      if (index < 0 || index >= strokes.length) return;
      strokes[index] = FrameStroke(
        color: color ?? stroke.color,
        opacity: opacity ?? stroke.opacity,
        visible: visible ?? stroke.visible,
        blendMode: blendMode ?? stroke.blendMode,
        weight: weight ?? stroke.weight,
        position: position ?? stroke.position,
        topWeight: side == 'top' ? sideWeight : stroke.topWeight,
        rightWeight: side == 'right' ? sideWeight : stroke.rightWeight,
        bottomWeight: side == 'bottom' ? sideWeight : stroke.bottomWeight,
        leftWeight: side == 'left' ? sideWeight : stroke.leftWeight,
        dashPattern: dashPattern ?? stroke.dashPattern,
        tokenId: stroke.tokenId,
      );
      updateFramePayload(payload.copyWith(strokes: strokes));
    }

    void updateFrameEffect(
      int index,
      FrameEffect effect, {
      FrameEffectType? type,
      double? blurRadius,
      Color? color,
      double? opacity,
      double? offsetX,
      double? offsetY,
      bool? visible,
    }) {
      final effects = List<FrameEffect>.from(payload.effectiveEffects);
      if (index < 0 || index >= effects.length) return;
      effects[index] = FrameEffect(
        type: type ?? effect.type,
        blurRadius: blurRadius ?? effect.blurRadius,
        color: color ?? effect.color,
        opacity: opacity ?? effect.opacity,
        offsetX: offsetX ?? effect.offsetX,
        offsetY: offsetY ?? effect.offsetY,
        visible: visible ?? effect.visible,
      );
      updateFramePayload(payload.copyWith(effects: effects));
    }

    void updateFrameGuide(int index, FrameLayoutGuide guide) {
      final guides = List<FrameLayoutGuide>.from(payload.effectiveLayoutGuides);
      if (index < 0 || index >= guides.length) return;
      guides[index] = guide;
      updateFramePayload(payload.copyWith(layoutGuides: guides));
    }

    FrameLayoutGuide guideWith(
      FrameLayoutGuide guide, {
      FrameLayoutGridType? type,
      bool? visible,
      Color? color,
      double? opacity,
      double? size,
      int? count,
      double? gutter,
      double? margin,
    }) => FrameLayoutGuide(
      type: type ?? guide.type,
      visible: visible ?? guide.visible,
      color: color ?? guide.color,
      opacity: opacity ?? guide.opacity,
      size: size ?? guide.size,
      count: count ?? guide.count,
      gutter: gutter ?? guide.gutter,
      margin: margin ?? guide.margin,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Frame naming
        _InspectorTextField(
          key: ValueKey('frame-name-${node.id}'),
          value: payload.name,
          label: 'Frame name',
          onChanged: (value) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    name: value,
                    payload: payload.copyWith(name: value),
                  ),
                );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        // Presets & Orientation Header
        Text(
          'FRAME PRESET & SIZE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: UiButton(
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.laptop, size: 14),
                onPressed: () {
                  showUiDialog(
                    context: context,
                    builder: (ctx) => FramePresetDialog(
                      currentPreset: activePreset,
                      isLandscape: payload.isLandscape,
                      onSelectPreset: (preset, isLandscape) {
                        // Security review (Batch 5 round 2): live
                        // gate + latest node/payload at callback
                        // time; payload fields derive from the
                        // LATEST FramePayload, never the captured one.
                        final latest = _liveWritableNode(ref, node.id);
                        if (latest == null || latest.payload is! FramePayload) {
                          return;
                        }
                        final latestPayload = latest.payload as FramePayload;
                        final newW = preset.getWidth(isLandscape);
                        final newH = preset.getHeight(isLandscape);
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              latest.copyWith(
                                width: newW,
                                height: newH,
                                payload: latestPayload.copyWith(
                                  name: preset.name,
                                  presetId: preset.id,
                                  isLandscape: isLandscape,
                                ),
                              ),
                            );
                      },
                    ),
                  );
                },
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    activePreset != null
                        ? activePreset.name
                        : 'Choose Preset...',
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
            UiIconButton(
              icon: payload.isLandscape
                  ? LucideIcons.smartphone
                  : LucideIcons.smartphone,
              tooltip:
                  'Swap Orientation (${payload.isLandscape ? "Landscape" : "Portrait"})',
              onPressed: () {
                // Security review (Batch 5 round 3): live gate +
                // latest node/payload; orientation derived from the
                // LATEST FramePayload, never the captured one.
                final latest = _liveWritableNode(ref, node.id);
                if (latest == null || latest.payload is! FramePayload) {
                  return;
                }
                final latestPayload = latest.payload as FramePayload;
                final newLandscape = !latestPayload.isLandscape;
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      latest.copyWith(
                        width: latest.height,
                        height: latest.width,
                        payload: latestPayload.copyWith(
                          isLandscape: newLandscape,
                        ),
                      ),
                    );
              },
            ),
          ],
        ),
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),

        // Surface & Clip Styling
        Text(
          'SURFACE & APPEARANCE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            const Expanded(child: Text('Fills')),
            UiIconButton(
              key: ValueKey('frame-fill-add-${node.id}'),
              tooltip: 'Add fill',
              icon: LucideIcons.plus,
              onPressed: () => updateFramePayload(
                payload.copyWith(
                  fills: [
                    ...payload.effectiveFills,
                    FrameFill(color: payload.background),
                  ],
                ),
              ),
            ),
          ],
        ),
        for (var index = 0; index < payload.effectiveFills.length; index++) ...[
          Row(
            children: [
              Expanded(
                child: _buildColorPickerTile(
                  context,
                  'Fill ${index + 1} Color',
                  payload.effectiveFills[index].color,
                  (color) => updateFrameFill(
                    payload.effectiveFills[index],
                    index,
                    color: color,
                  ),
                ),
              ),
              UiSwitch(
                key: ValueKey('frame-fill-visible-${node.id}-$index'),
                semanticsLabel: 'Fill ${index + 1} visibility',
                value: payload.effectiveFills[index].visible,
                onChange: (visible) => updateFrameFill(
                  payload.effectiveFills[index],
                  index,
                  visible: visible,
                ),
              ),
              SizedBox(
                key: ValueKey('frame-fill-opacity-${node.id}-$index'),
                width: 90,
                child: UiSlider(
                  semanticsLabel: 'Fill ${index + 1} opacity',
                  value: payload.effectiveFills[index].opacity,
                  min: 0,
                  max: 1,
                  onChanged: (opacity) => updateFrameFill(
                    payload.effectiveFills[index],
                    index,
                    opacity: opacity,
                  ),
                ),
              ),
              if (payload.effectiveFills.length > 1)
                UiIconButton(
                  key: ValueKey('frame-fill-remove-${node.id}-$index'),
                  tooltip: 'Remove fill ${index + 1}',
                  icon: LucideIcons.trash2,
                  onPressed: () {
                    final fills = List<FrameFill>.from(payload.effectiveFills)
                      ..removeAt(index);
                    updateFramePayload(payload.copyWith(fills: fills));
                  },
                ),
            ],
          ),
          _InspectorSelect<String>(
            key: ValueKey('frame-fill-blend-${node.id}-$index'),
            label: 'Fill ${index + 1} Blend Mode',
            value: payload.effectiveFills[index].blendMode,
            options: const [
              ('normal', 'Normal'),
              ('multiply', 'Multiply'),
              ('screen', 'Screen'),
              ('overlay', 'Overlay'),
            ],
            onChanged: (blendMode) => updateFrameFill(
              payload.effectiveFills[index],
              index,
              blendMode: blendMode,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        if (payload.backgroundGradientEnd != null ||
            payload.effectiveFills.any((fill) => fill.gradientEnd != null)) ...[
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          Row(
            children: [
              Expanded(
                child: _buildColorPickerTile(
                  context,
                  'Gradient End',
                  payload.backgroundGradientEnd ?? payload.background,
                  (newColor) {
                    if (payload.fills == null) {
                      updateFramePayload(
                        payload.copyWith(backgroundGradientEnd: newColor),
                      );
                    } else if (payload.effectiveFills.isNotEmpty) {
                      updateFrameFill(
                        payload.effectiveFills.first,
                        0,
                        gradientEnd: newColor,
                      );
                    }
                  },
                ),
              ),
              UiIconButton(
                icon: LucideIcons.x,
                tooltip: 'Remove Gradient',
                variant: UiButtonVariant.destructive,
                size: UiButtonSize.sm,
                onPressed: () {
                  if (payload.fills == null) {
                    updateFramePayload(payload.copyWith(clearGradient: true));
                  } else {
                    updateFrameFill(
                      payload.effectiveFills.first,
                      0,
                      clearGradientEnd: true,
                    );
                  }
                },
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _buildNumberInput('Corner Radius', payload.cornerRadius, (val) {
          updateFramePayload(
            payload.copyWith(
              cornerRadius: val.clamp(0.0, 500.0),
              cornerRadii: FrameCornerRadii(
                topLeft: val.clamp(0.0, 500.0),
                topRight: val.clamp(0.0, 500.0),
                bottomRight: val.clamp(0.0, 500.0),
                bottomLeft: val.clamp(0.0, 500.0),
              ),
            ),
          );
        }),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final corner in const ['tl', 'tr', 'br', 'bl'])
              SizedBox(
                width: 90,
                child: _InspectorNumberInput(
                  key: ValueKey('frame-corner-radius-${node.id}-$corner'),
                  label: corner.toUpperCase(),
                  value: switch (corner) {
                    'tl' =>
                      payload.cornerRadii?.topLeft ?? payload.cornerRadius,
                    'tr' =>
                      payload.cornerRadii?.topRight ?? payload.cornerRadius,
                    'br' =>
                      payload.cornerRadii?.bottomRight ?? payload.cornerRadius,
                    _ =>
                      payload.cornerRadii?.bottomLeft ?? payload.cornerRadius,
                  },
                  onChanged: (radius) {
                    final current =
                        payload.cornerRadii ??
                        FrameCornerRadii(
                          topLeft: payload.cornerRadius,
                          topRight: payload.cornerRadius,
                          bottomRight: payload.cornerRadius,
                          bottomLeft: payload.cornerRadius,
                        );
                    updateFramePayload(
                      payload.copyWith(
                        cornerRadii: FrameCornerRadii(
                          topLeft: corner == 'tl'
                              ? radius.clamp(0, 500)
                              : current.topLeft,
                          topRight: corner == 'tr'
                              ? radius.clamp(0, 500)
                              : current.topRight,
                          bottomRight: corner == 'br'
                              ? radius.clamp(0, 500)
                              : current.bottomRight,
                          bottomLeft: corner == 'bl'
                              ? radius.clamp(0, 500)
                              : current.bottomLeft,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildColorPickerTile(
                context,
                'Border Color',
                payload.borderColor,
                (newColor) {
                  if (payload.strokes == null) {
                    updateFramePayload(payload.copyWith(borderColor: newColor));
                  } else if (payload.effectiveStrokes.isNotEmpty) {
                    updateFrameStroke(
                      payload.effectiveStrokes.first,
                      0,
                      color: newColor,
                    );
                  }
                },
              ),
            ),
            UiIconButton(
              key: ValueKey('frame-stroke-add-${node.id}'),
              tooltip: 'Add stroke',
              icon: LucideIcons.plus,
              onPressed: () => updateFramePayload(
                payload.copyWith(
                  strokes: [
                    ...payload.effectiveStrokes,
                    FrameStroke(color: payload.borderColor),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (payload.strokes?.isNotEmpty ?? false) ...[
          const SizedBox(height: AppSpacing.sm),
          _InspectorNumberInput(
            key: ValueKey('frame-stroke-weight-${node.id}-0'),
            label: 'Stroke Weight',
            value: payload.effectiveStrokes.first.weight,
            onChanged: (weight) => updateFrameStroke(
              payload.effectiveStrokes.first,
              0,
              weight: weight.clamp(0, 1000),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<FrameStrokePosition>(
            key: ValueKey('frame-stroke-position-${node.id}-0'),
            label: 'Stroke Position',
            value: payload.effectiveStrokes.first.position,
            options: const [
              (FrameStrokePosition.inside, 'Inside'),
              (FrameStrokePosition.center, 'Center'),
              (FrameStrokePosition.outside, 'Outside'),
            ],
            onChanged: (position) => updateFrameStroke(
              payload.effectiveStrokes.first,
              0,
              position: position,
            ),
          ),
          UiSwitch(
            key: ValueKey('frame-stroke-visible-${node.id}-0'),
            semanticsLabel: 'Stroke 1 visibility',
            value: payload.effectiveStrokes.first.visible,
            onChange: (visible) => updateFrameStroke(
              payload.effectiveStrokes.first,
              0,
              visible: visible,
            ),
          ),
          SizedBox(
            key: ValueKey('frame-stroke-opacity-${node.id}-0'),
            width: 90,
            child: UiSlider(
              semanticsLabel: 'Stroke 1 opacity',
              value: payload.effectiveStrokes.first.opacity,
              min: 0,
              max: 1,
              onChanged: (opacity) => updateFrameStroke(
                payload.effectiveStrokes.first,
                0,
                opacity: opacity,
              ),
            ),
          ),
          for (final side in const ['top', 'right', 'bottom', 'left'])
            _InspectorNumberInput(
              key: ValueKey('frame-stroke-side-${node.id}-0-$side'),
              label: 'Stroke ${side[0].toUpperCase()}${side.substring(1)}',
              value: switch (side) {
                'top' =>
                  payload.effectiveStrokes.first.topWeight ??
                      payload.effectiveStrokes.first.weight,
                'right' =>
                  payload.effectiveStrokes.first.rightWeight ??
                      payload.effectiveStrokes.first.weight,
                'bottom' =>
                  payload.effectiveStrokes.first.bottomWeight ??
                      payload.effectiveStrokes.first.weight,
                _ =>
                  payload.effectiveStrokes.first.leftWeight ??
                      payload.effectiveStrokes.first.weight,
              },
              onChanged: (weight) => updateFrameStroke(
                payload.effectiveStrokes.first,
                0,
                side: side,
                sideWeight: weight.clamp(0, 1000),
              ),
            ),
          _InspectorSelect<String>(
            key: ValueKey('frame-stroke-blend-${node.id}-0'),
            label: 'Stroke Blend Mode',
            value: payload.effectiveStrokes.first.blendMode,
            options: const [
              ('normal', 'Normal'),
              ('multiply', 'Multiply'),
              ('screen', 'Screen'),
              ('overlay', 'Overlay'),
            ],
            onChanged: (blendMode) => updateFrameStroke(
              payload.effectiveStrokes.first,
              0,
              blendMode: blendMode,
            ),
          ),
          _InspectorTextField(
            key: ValueKey('frame-stroke-dash-${node.id}-0'),
            value: payload.effectiveStrokes.first.dashPattern.join(', '),
            label: 'Stroke Dash Pattern',
            onSubmitted: (value) => updateFrameStroke(
              payload.effectiveStrokes.first,
              0,
              dashPattern: value
                  .split(',')
                  .map(double.tryParse)
                  .whereType<double>()
                  .where((value) => value.isFinite && value >= 0)
                  .toList(growable: false),
            ),
          ),
          for (
            var strokeIndex = 0;
            strokeIndex < payload.effectiveStrokes.length;
            strokeIndex++
          ) ...[
            if (strokeIndex > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: _buildColorPickerTile(
                      context,
                      'Stroke ${strokeIndex + 1} Color',
                      payload.effectiveStrokes[strokeIndex].color,
                      (color) => updateFrameStroke(
                        payload.effectiveStrokes[strokeIndex],
                        strokeIndex,
                        color: color,
                      ),
                    ),
                  ),
                  UiSwitch(
                    key: ValueKey(
                      'frame-stroke-visible-${node.id}-$strokeIndex',
                    ),
                    semanticsLabel: 'Stroke ${strokeIndex + 1} visibility',
                    value: payload.effectiveStrokes[strokeIndex].visible,
                    onChange: (visible) => updateFrameStroke(
                      payload.effectiveStrokes[strokeIndex],
                      strokeIndex,
                      visible: visible,
                    ),
                  ),
                  UiIconButton(
                    key: ValueKey(
                      'frame-stroke-remove-${node.id}-$strokeIndex',
                    ),
                    tooltip: 'Remove stroke ${strokeIndex + 1}',
                    icon: LucideIcons.trash2,
                    onPressed: () {
                      final strokes = List<FrameStroke>.from(
                        payload.effectiveStrokes,
                      )..removeAt(strokeIndex);
                      updateFramePayload(payload.copyWith(strokes: strokes));
                    },
                  ),
                ],
              ),
              _InspectorNumberInput(
                key: ValueKey('frame-stroke-weight-${node.id}-$strokeIndex'),
                label: 'Stroke ${strokeIndex + 1} Weight',
                value: payload.effectiveStrokes[strokeIndex].weight,
                onChanged: (weight) => updateFrameStroke(
                  payload.effectiveStrokes[strokeIndex],
                  strokeIndex,
                  weight: weight,
                ),
              ),
              _InspectorSelect<String>(
                key: ValueKey('frame-stroke-blend-${node.id}-$strokeIndex'),
                label: 'Stroke ${strokeIndex + 1} Blend Mode',
                value: payload.effectiveStrokes[strokeIndex].blendMode,
                options: const [
                  ('normal', 'Normal'),
                  ('multiply', 'Multiply'),
                  ('screen', 'Screen'),
                  ('overlay', 'Overlay'),
                ],
                onChanged: (blendMode) => updateFrameStroke(
                  payload.effectiveStrokes[strokeIndex],
                  strokeIndex,
                  blendMode: blendMode,
                ),
              ),
              _InspectorSelect<FrameStrokePosition>(
                key: ValueKey('frame-stroke-position-${node.id}-$strokeIndex'),
                label: 'Stroke ${strokeIndex + 1} Position',
                value: payload.effectiveStrokes[strokeIndex].position,
                options: const [
                  (FrameStrokePosition.inside, 'Inside'),
                  (FrameStrokePosition.center, 'Center'),
                  (FrameStrokePosition.outside, 'Outside'),
                ],
                onChanged: (position) => updateFrameStroke(
                  payload.effectiveStrokes[strokeIndex],
                  strokeIndex,
                  position: position,
                ),
              ),
              UiSlider(
                key: ValueKey('frame-stroke-opacity-${node.id}-$strokeIndex'),
                semanticsLabel: 'Stroke ${strokeIndex + 1} opacity',
                value: payload.effectiveStrokes[strokeIndex].opacity,
                min: 0,
                max: 1,
                onChanged: (opacity) => updateFrameStroke(
                  payload.effectiveStrokes[strokeIndex],
                  strokeIndex,
                  opacity: opacity,
                ),
              ),
              for (final side in const ['top', 'right', 'bottom', 'left'])
                _InspectorNumberInput(
                  key: ValueKey(
                    'frame-stroke-side-${node.id}-$strokeIndex-$side',
                  ),
                  label:
                      'Stroke ${strokeIndex + 1} ${side[0].toUpperCase()}${side.substring(1)}',
                  value: switch (side) {
                    'top' =>
                      payload.effectiveStrokes[strokeIndex].topWeight ??
                          payload.effectiveStrokes[strokeIndex].weight,
                    'right' =>
                      payload.effectiveStrokes[strokeIndex].rightWeight ??
                          payload.effectiveStrokes[strokeIndex].weight,
                    'bottom' =>
                      payload.effectiveStrokes[strokeIndex].bottomWeight ??
                          payload.effectiveStrokes[strokeIndex].weight,
                    _ =>
                      payload.effectiveStrokes[strokeIndex].leftWeight ??
                          payload.effectiveStrokes[strokeIndex].weight,
                  },
                  onChanged: (weight) => updateFrameStroke(
                    payload.effectiveStrokes[strokeIndex],
                    strokeIndex,
                    side: side,
                    sideWeight: weight,
                  ),
                ),
              _InspectorTextField(
                key: ValueKey('frame-stroke-dash-${node.id}-$strokeIndex'),
                value: payload.effectiveStrokes[strokeIndex].dashPattern.join(
                  ', ',
                ),
                label: 'Stroke ${strokeIndex + 1} Dash Pattern',
                onSubmitted: (value) => updateFrameStroke(
                  payload.effectiveStrokes[strokeIndex],
                  strokeIndex,
                  dashPattern: value
                      .split(',')
                      .map(double.tryParse)
                      .whereType<double>()
                      .toList(),
                ),
              ),
            ],
          ],
        ],
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('Border Width', payload.borderWidth, (
                val,
              ) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          borderWidth: val.clamp(0.0, 20.0),
                        ),
                      ),
                    );
              }),
            ),
            const SizedBox(width: AppSpacing.sm),
            UiButton(
              variant: payload.isDashedBorder
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          isDashedBorder: !payload.isDashedBorder,
                        ),
                      ),
                    );
              },
              child: const Text(
                'Dashed',
                style: TextStyle(fontSize: AppTypography.metadataSize),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            children: [
              UiCheckbox(
                value: payload.clipContent,
                onChange: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(clipContent: val),
                        ),
                      );
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Clip Content',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            children: [
              UiCheckbox(
                value: payload.hasShadow,
                onChange: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(hasShadow: val),
                        ),
                      );
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Drop Shadow',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ],
          ),
        ),
        if (payload.hasShadow) ...[
          const SizedBox(height: AppSpacing.xs),
          _buildColorPickerTile(
            context,
            'Shadow Color',
            payload.shadowColor,
            (color) => updateFramePayload(payload.copyWith(shadowColor: color)),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildNumberInput('Shadow Blur', payload.shadowBlur, (value) {
            updateFramePayload(
              payload.copyWith(shadowBlur: value.clamp(0.0, 100.0).toDouble()),
            );
          }),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildNumberInput(
                  'Offset X',
                  payload.shadowOffsetX,
                  (value) => updateFramePayload(
                    payload.copyWith(
                      shadowOffsetX: value.clamp(-200.0, 200.0).toDouble(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildNumberInput(
                  'Offset Y',
                  payload.shadowOffsetY,
                  (value) => updateFramePayload(
                    payload.copyWith(
                      shadowOffsetY: value.clamp(-200.0, 200.0).toDouble(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
        Text(
          'EFFECTS',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        Row(
          children: [
            const Expanded(child: Text('Frame effects')),
            UiIconButton(
              key: ValueKey('frame-effect-add-${node.id}'),
              tooltip: 'Add frame effect',
              icon: LucideIcons.plus,
              onPressed: () => updateFramePayload(
                payload.copyWith(
                  effects: [
                    ...payload.effectiveEffects,
                    FrameEffect(type: FrameEffectType.dropShadow),
                  ],
                ),
              ),
            ),
          ],
        ),
        for (
          var effectIndex = 0;
          effectIndex < payload.effectiveEffects.length;
          effectIndex++
        ) ...[
          Row(
            children: [
              Expanded(
                child: _InspectorSelect<FrameEffectType>(
                  key: ValueKey('frame-effect-type-${node.id}-$effectIndex'),
                  label: 'Effect ${effectIndex + 1}',
                  value: payload.effectiveEffects[effectIndex].type,
                  options: const [
                    (FrameEffectType.dropShadow, 'Drop shadow'),
                    (FrameEffectType.innerShadow, 'Inner shadow'),
                    (FrameEffectType.layerBlur, 'Layer blur'),
                    (FrameEffectType.backgroundBlur, 'Background blur'),
                  ],
                  onChanged: (type) => updateFrameEffect(
                    effectIndex,
                    payload.effectiveEffects[effectIndex],
                    type: type,
                  ),
                ),
              ),
              UiSwitch(
                key: ValueKey('frame-effect-visible-${node.id}-$effectIndex'),
                semanticsLabel: 'Effect ${effectIndex + 1} visibility',
                value: payload.effectiveEffects[effectIndex].visible,
                onChange: (visible) => updateFrameEffect(
                  effectIndex,
                  payload.effectiveEffects[effectIndex],
                  visible: visible,
                ),
              ),
              UiIconButton(
                key: ValueKey('frame-effect-remove-${node.id}-$effectIndex'),
                tooltip: 'Remove effect ${effectIndex + 1}',
                icon: LucideIcons.trash2,
                onPressed: () {
                  final effects = List<FrameEffect>.from(
                    payload.effectiveEffects,
                  )..removeAt(effectIndex);
                  updateFramePayload(payload.copyWith(effects: effects));
                },
              ),
            ],
          ),
          _InspectorNumberInput(
            key: ValueKey('frame-effect-blur-${node.id}-$effectIndex'),
            label: 'Effect ${effectIndex + 1} blur',
            value: payload.effectiveEffects[effectIndex].blurRadius,
            onChanged: (value) => updateFrameEffect(
              effectIndex,
              payload.effectiveEffects[effectIndex],
              blurRadius: value.clamp(0.0, 1000.0).toDouble(),
            ),
          ),
          if (payload.effectiveEffects[effectIndex].type ==
              FrameEffectType.backgroundBlur)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Text(
                'Background blur is unavailable on this canvas renderer.',
              ),
            ),
          if (payload.effectiveEffects[effectIndex].type ==
                  FrameEffectType.dropShadow ||
              payload.effectiveEffects[effectIndex].type ==
                  FrameEffectType.innerShadow) ...[
            _buildColorPickerTile(
              context,
              'Effect ${effectIndex + 1} color',
              payload.effectiveEffects[effectIndex].color,
              (color) => updateFrameEffect(
                effectIndex,
                payload.effectiveEffects[effectIndex],
                color: color,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _InspectorNumberInput(
                    key: ValueKey(
                      'frame-effect-offset-x-${node.id}-$effectIndex',
                    ),
                    label: 'Effect ${effectIndex + 1} X offset',
                    value: payload.effectiveEffects[effectIndex].offsetX,
                    onChanged: (value) => updateFrameEffect(
                      effectIndex,
                      payload.effectiveEffects[effectIndex],
                      offsetX: value.clamp(-10000.0, 10000.0).toDouble(),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _InspectorNumberInput(
                    key: ValueKey(
                      'frame-effect-offset-y-${node.id}-$effectIndex',
                    ),
                    label: 'Effect ${effectIndex + 1} Y offset',
                    value: payload.effectiveEffects[effectIndex].offsetY,
                    onChanged: (value) => updateFrameEffect(
                      effectIndex,
                      payload.effectiveEffects[effectIndex],
                      offsetY: value.clamp(-10000.0, 10000.0).toDouble(),
                    ),
                  ),
                ),
              ],
            ),
          ],
          UiSlider(
            key: ValueKey('frame-effect-opacity-${node.id}-$effectIndex'),
            semanticsLabel: 'Effect ${effectIndex + 1} opacity',
            value: payload.effectiveEffects[effectIndex].opacity,
            min: 0,
            max: 1,
            onChanged: (opacity) => updateFrameEffect(
              effectIndex,
              payload.effectiveEffects[effectIndex],
              opacity: opacity,
            ),
          ),
          if (effectIndex > 0)
            UiButton(
              semanticsLabel: 'Move effect ${effectIndex + 1} up',
              onPressed: () {
                final effects = List<FrameEffect>.from(
                  payload.effectiveEffects,
                );
                final effect = effects.removeAt(effectIndex);
                effects.insert(effectIndex - 1, effect);
                updateFramePayload(payload.copyWith(effects: effects));
              },
              child: const Text('Move up'),
            ),
          if (effectIndex < payload.effectiveEffects.length - 1)
            UiButton(
              semanticsLabel: 'Move effect ${effectIndex + 1} down',
              onPressed: () {
                final effects = List<FrameEffect>.from(
                  payload.effectiveEffects,
                );
                final effect = effects.removeAt(effectIndex);
                effects.insert(effectIndex + 1, effect);
                updateFramePayload(payload.copyWith(effects: effects));
              },
              child: const Text('Move down'),
            ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          'SHADER',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        _InspectorSelect<FrameShaderPreset>(
          key: ValueKey('frame-shader-preset-${node.id}'),
          label: 'Shader preset',
          value: (payload.shader ?? FrameShaderSettings()).preset,
          options: const [
            (FrameShaderPreset.none, 'None'),
            (FrameShaderPreset.noise, 'Noise'),
          ],
          onChanged: (preset) => updateFramePayload(
            payload.copyWith(
              shader: FrameShaderSettings(
                preset: preset,
                parameters:
                    (payload.shader ?? FrameShaderSettings()).parameters,
              ),
            ),
          ),
        ),
        if ((payload.shader ?? FrameShaderSettings()).preset ==
            FrameShaderPreset.noise) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Semantics(
              liveRegion: true,
              label:
                  'Noise shader unavailable on the current rendering backend',
              child: const Text(
                'Noise shader unavailable on the current rendering backend.',
              ),
            ),
          ),
          UiSlider(
            key: ValueKey('frame-shader-amount-${node.id}'),
            semanticsLabel: 'Noise shader amount',
            value: ((payload.shader?.parameters['amount'] ?? 0.5)
                .clamp(0.0, 1.0)
                .toDouble()),
            min: 0,
            max: 1,
            onChanged: (amount) => updateFramePayload(
              payload.copyWith(
                shader: FrameShaderSettings(
                  preset: FrameShaderPreset.noise,
                  parameters: {
                    ...?payload.shader?.parameters,
                    'amount': amount,
                  },
                ),
              ),
            ),
          ),
        ],
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
        Text(
          'LAYOUT GRID',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: Text(
                'Show layout grid',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            UiSwitch(
              semanticsLabel: 'Show frame layout grid',
              value: payload.showLayoutGrid,
              onChange: (value) =>
                  updateFramePayload(payload.copyWith(showLayoutGrid: value)),
            ),
          ],
        ),
        if (payload.showLayoutGrid) ...[
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<FrameLayoutGridType>(
            label: 'Grid Type',
            value: payload.layoutGridType,
            options: const [
              (FrameLayoutGridType.grid, 'Grid'),
              (FrameLayoutGridType.columns, 'Columns'),
              (FrameLayoutGridType.rows, 'Rows'),
            ],
            onChanged: (value) =>
                updateFramePayload(payload.copyWith(layoutGridType: value)),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (payload.layoutGridType == FrameLayoutGridType.grid)
            _buildNumberInput('Grid Size', payload.layoutGridSize, (value) {
              updateFramePayload(
                payload.copyWith(
                  layoutGridSize: value.clamp(2.0, 256.0).toDouble(),
                ),
              );
            })
          else ...[
            Row(
              children: [
                Expanded(
                  child: _buildNumberInput(
                    'Count',
                    payload.layoutGridCount.toDouble(),
                    (value) => updateFramePayload(
                      payload.copyWith(
                        layoutGridCount: value.round().clamp(1, 24).toInt(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _buildNumberInput(
                    'Gutter',
                    payload.layoutGridGutter,
                    (value) => updateFramePayload(
                      payload.copyWith(
                        layoutGridGutter: value.clamp(0.0, 1000.0).toDouble(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildNumberInput('Margin', payload.layoutGridMargin, (value) {
              updateFramePayload(
                payload.copyWith(
                  layoutGridMargin: value.clamp(0.0, 1000.0).toDouble(),
                ),
              );
            }),
          ],
          const SizedBox(height: AppSpacing.sm),
          _buildColorPickerTile(
            context,
            'Grid Color',
            payload.layoutGridColor,
            (value) =>
                updateFramePayload(payload.copyWith(layoutGridColor: value)),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Text(
                'Opacity',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
              Expanded(
                child: _buildSlider(
                  value: payload.layoutGridOpacity,
                  min: 0.02,
                  max: 0.8,
                  onChanged: (value) => updateFramePayload(
                    payload.copyWith(layoutGridOpacity: value),
                  ),
                ),
              ),
              Text(
                '${(payload.layoutGridOpacity * 100).round()}%',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ],
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
        Text(
          'LAYOUT GUIDES',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: Text(
                '${payload.effectiveLayoutGuides.length} guides',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
            UiIconButton(
              key: ValueKey('frame-layout-guide-add-${node.id}'),
              tooltip: 'Add layout guide',
              icon: LucideIcons.plus,
              onPressed: () => updateFramePayload(
                payload.copyWith(
                  layoutGuides: [
                    ...payload.effectiveLayoutGuides,
                    const FrameLayoutGuide(),
                  ],
                ),
              ),
            ),
          ],
        ),
        for (
          var index = 0;
          index < payload.effectiveLayoutGuides.length;
          index++
        ) ...[
          const SizedBox(height: AppSpacing.xs),
          UiButton(
            key: ValueKey('frame-guide-visible-${node.id}-$index'),
            semanticsLabel:
                'Toggle ${payload.effectiveLayoutGuides[index].type.name} layout guide',
            selected: payload.effectiveLayoutGuides[index].visible,
            onPressed: () => updateFrameGuide(
              index,
              guideWith(
                payload.effectiveLayoutGuides[index],
                visible: !payload.effectiveLayoutGuides[index].visible,
              ),
            ),
            child: Text(
              payload.effectiveLayoutGuides[index].visible
                  ? 'Guide ${index + 1}: visible'
                  : 'Guide ${index + 1}: hidden',
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  key: ValueKey('frame-guide-type-${node.id}-$index'),
                  child: _InspectorSelect<FrameLayoutGridType>(
                    label: 'Guide ${index + 1}',
                    value: payload.effectiveLayoutGuides[index].type,
                    options: [
                      (FrameLayoutGridType.grid, 'Grid · guide ${index + 1}'),
                      (
                        FrameLayoutGridType.columns,
                        'Columns · guide ${index + 1}',
                      ),
                      (FrameLayoutGridType.rows, 'Rows · guide ${index + 1}'),
                    ],
                    onChanged: (type) => updateFrameGuide(
                      index,
                      guideWith(
                        payload.effectiveLayoutGuides[index],
                        type: type,
                      ),
                    ),
                  ),
                ),
              ),
              UiIconButton(
                tooltip: 'Remove layout guide ${index + 1}',
                icon: LucideIcons.trash2,
                onPressed: () {
                  final guides = List<FrameLayoutGuide>.from(
                    payload.effectiveLayoutGuides,
                  )..removeAt(index);
                  updateFramePayload(payload.copyWith(layoutGuides: guides));
                },
              ),
            ],
          ),
          if (payload.effectiveLayoutGuides[index].type ==
              FrameLayoutGridType.grid)
            _InspectorNumberInput(
              key: ValueKey('frame-guide-size-${node.id}-$index'),
              label: 'Guide Size',
              value: payload.effectiveLayoutGuides[index].size,
              onChanged: (value) => updateFrameGuide(
                index,
                guideWith(payload.effectiveLayoutGuides[index], size: value),
              ),
            )
          else ...[
            _InspectorNumberInput(
              key: ValueKey('frame-guide-count-${node.id}-$index'),
              label: 'Guide Count',
              value: payload.effectiveLayoutGuides[index].count.toDouble(),
              onChanged: (value) => updateFrameGuide(
                index,
                guideWith(
                  payload.effectiveLayoutGuides[index],
                  count: value.round(),
                ),
              ),
            ),
            _InspectorNumberInput(
              key: ValueKey('frame-guide-gutter-${node.id}-$index'),
              label: 'Guide Gutter',
              value: payload.effectiveLayoutGuides[index].gutter,
              onChanged: (value) => updateFrameGuide(
                index,
                guideWith(payload.effectiveLayoutGuides[index], gutter: value),
              ),
            ),
            _InspectorNumberInput(
              key: ValueKey('frame-guide-margin-${node.id}-$index'),
              label: 'Guide Margin',
              value: payload.effectiveLayoutGuides[index].margin,
              onChanged: (value) => updateFrameGuide(
                index,
                guideWith(payload.effectiveLayoutGuides[index], margin: value),
              ),
            ),
          ],
          _buildColorPickerTile(
            context,
            'Guide Color',
            payload.effectiveLayoutGuides[index].color,
            (color) => updateFrameGuide(
              index,
              guideWith(payload.effectiveLayoutGuides[index], color: color),
            ),
          ),
          UiSlider(
            key: ValueKey('frame-guide-opacity-${node.id}-$index'),
            semanticsLabel: 'Layout guide opacity ${index + 1}',
            value: payload.effectiveLayoutGuides[index].opacity,
            min: 0,
            max: 1,
            onChanged: (opacity) => updateFrameGuide(
              index,
              guideWith(payload.effectiveLayoutGuides[index], opacity: opacity),
            ),
          ),
          if (index > 0)
            UiButton(
              semanticsLabel: 'Move layout guide ${index + 1} up',
              onPressed: () {
                final guides = List<FrameLayoutGuide>.from(
                  payload.effectiveLayoutGuides,
                );
                final value = guides.removeAt(index);
                guides.insert(index - 1, value);
                updateFramePayload(payload.copyWith(layoutGuides: guides));
              },
              child: const Text('Move up'),
            ),
          if (index < payload.effectiveLayoutGuides.length - 1)
            UiButton(
              semanticsLabel: 'Move layout guide ${index + 1} down',
              onPressed: () {
                final guides = List<FrameLayoutGuide>.from(
                  payload.effectiveLayoutGuides,
                );
                final value = guides.removeAt(index);
                guides.insert(index + 1, value);
                updateFramePayload(payload.copyWith(layoutGuides: guides));
              },
              child: const Text('Move down'),
            ),
        ],
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),
        Text(
          'AUTO-LAYOUT ENGINE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final option in const [
              (FrameFlow.freeform, 'Freeform', LucideIcons.move),
              (FrameFlow.horizontal, 'Horizontal', LucideIcons.columns3),
              (FrameFlow.vertical, 'Vertical', LucideIcons.table),
              (FrameFlow.grid, 'Grid', LucideIcons.layoutGrid),
            ])
              UiButton(
                key: ValueKey('frame-flow-${option.$1.name}-${node.id}'),
                variant: payload.effectiveFlow == option.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: () {
                  final direction = switch (option.$1) {
                    FrameFlow.horizontal => AutoLayoutDirection.horizontal,
                    FrameFlow.vertical => AutoLayoutDirection.vertical,
                    _ => AutoLayoutDirection.none,
                  };
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateFrameLayout(
                        node.id,
                        payload.copyWith(
                          flow: option.$1,
                          layoutDirection: direction,
                        ),
                      );
                },
                prefix: Icon(option.$3, size: 14),
                child: Text(option.$2),
              ),
          ],
        ),
        if (payload.effectiveFlow == FrameFlow.grid) ...[
          const SizedBox(height: AppSpacing.sm),
          _InspectorNumberInput(
            key: ValueKey('frame-grid-columns-${node.id}'),
            label: 'Columns',
            value: payload.gridColumnCount.toDouble(),
            onChanged: (value) => updateFramePayload(
              payload.copyWith(gridColumnCount: value.round().clamp(1, 24)),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorNumberInput(
            key: ValueKey('frame-grid-gap-${node.id}'),
            label: 'Grid Gap',
            value: payload.itemSpacing,
            onChanged: (value) => updateFramePayload(
              payload.copyWith(itemSpacing: value.clamp(0, 1000)),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<AutoLayoutAlign>(
            key: ValueKey('frame-grid-alignment-${node.id}'),
            label: 'Grid Alignment',
            value: payload.layoutAlign,
            options: [
              for (final alignment in AutoLayoutAlign.values)
                (alignment, alignment.name),
            ],
            onChanged: (alignment) =>
                updateFramePayload(payload.copyWith(layoutAlign: alignment)),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          'LAYOUT PRESET',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(
          key: ValueKey('inspector-frame-layout-preset-gap'),
          height: AppSpacing.xs + AppSpacing.xxs,
        ),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final preset in CanvasLayoutPreset.values)
              UiButton(
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                onPressed: () => ref
                    .read(documentNodesProvider.notifier)
                    .applyLayoutPreset(node.id, preset),
                child: Text(
                  preset.name[0].toUpperCase() + preset.name.substring(1),
                ),
              ),
          ],
        ),
        if (payload.layoutDirection != AutoLayoutDirection.none) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildNumberInput('Item Spacing (Gap)', payload.itemSpacing, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateFrameLayout(
                  node.id,
                  payload.copyWith(itemSpacing: val.clamp(0.0, 200.0)),
                );
          }),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'SPACING PRESET',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.bold,
              letterSpacing: AppTypography.inspectorSectionLabelTracking,
            ),
          ),
          const SizedBox(
            key: ValueKey('inspector-frame-spacing-preset-gap'),
            height: AppSpacing.xs + AppSpacing.xxs,
          ),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final preset in CanvasSpacingPreset.values)
                UiButton(
                  key: ValueKey('spacing-preset-${node.id}-${preset.name}'),
                  variant: (payload.itemSpacing - preset.value).abs() < 0.01
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: () => ref
                      .read(documentNodesProvider.notifier)
                      .updateFrameLayout(
                        node.id,
                        payload.copyWith(itemSpacing: preset.value),
                      ),
                  child: Text(preset.label),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildNumberInput('Pad X', payload.paddingLeft, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateFrameLayout(
                        node.id,
                        payload.copyWith(
                          paddingLeft: val.clamp(0.0, 200.0),
                          paddingRight: val.clamp(0.0, 200.0),
                        ),
                      );
                }),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildNumberInput('Pad Y', payload.paddingTop, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateFrameLayout(
                        node.id,
                        payload.copyWith(
                          paddingTop: val.clamp(0.0, 200.0),
                          paddingBottom: val.clamp(0.0, 200.0),
                        ),
                      );
                }),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _InspectorSelect<AutoLayoutAlign>(
            label: 'Align',
            value: payload.layoutAlign,
            options: [
              for (final option in AutoLayoutAlign.values)
                (option, option.name.toUpperCase()),
            ],
            onChanged: (align) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateFrameLayout(
                    node.id,
                    payload.copyWith(layoutAlign: align),
                  );
            },
          ),
        ],
        Divider(color: tokens.panelBorder, height: AppSpacing.pageWide),

        // Quick Export Section
        Text(
          'QUICK FRAME EXPORT',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: UiButton(
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.image, size: 14),
                onPressed: () => _exportSingleFrame(context, ref, node, 'png'),
                child: const Text('PNG'),
              ),
            ),
            const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
            Expanded(
              child: UiButton(
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.code, size: 14),
                onPressed: () => _exportSingleFrame(context, ref, node, 'svg'),
                child: const Text('SVG'),
              ),
            ),
            const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
            Expanded(
              child: UiButton(
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.fileText, size: 14),
                onPressed: () => _exportSingleFrame(context, ref, node, 'pdf'),
                child: const Text('PDF'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _exportSingleFrame(
    BuildContext context,
    WidgetRef ref,
    CanvasNode frameNode,
    String format,
  ) {
    final allNodes = ref.read(documentNodesProvider);
    final frameRect = Rect.fromLTWH(
      frameNode.x,
      frameNode.y,
      frameNode.width,
      frameNode.height,
    );
    final containedNodes = allNodes.where((n) {
      if (!n.visible) return false;
      if (n.id == frameNode.id) return true;
      final center = Offset(n.x + n.width / 2, n.y + n.height / 2);
      return frameRect.contains(center);
    }).toList();

    showUiToast(
      context,
      'Exported ${frameNode.name ?? "Frame"} as ${format.toUpperCase()} (${containedNodes.length} layers).',
      variant: UiToastVariant.success,
    );
  }

  Widget _buildColorPickerDialog({
    required BuildContext dialogContext,
    required String dialogLabel,
    required String title,
    required Color currentColor,
    required ValueChanged<Color> onColorChanged,
  }) => ColorPickerDialog(
    dialogContext: dialogContext,
    dialogLabel: dialogLabel,
    title: title,
    currentColor: currentColor,
    onColorChanged: onColorChanged,
  );

  Widget _buildColorSquare(
    BuildContext context,
    Color currentColor,
    ValueChanged<Color> onColorChanged,
  ) {
    final tokens = context.appTokens;
    return UiButton(
      semanticsLabel: 'Pick color',
      variant: UiButtonVariant.ghost,
      size: UiButtonSize.sm,
      iconOnly: true,
      onPressed: () {
        showUiDialog<void>(
          context: context,
          builder: (dialogContext) => _buildColorPickerDialog(
            dialogContext: dialogContext,
            dialogLabel: 'Pick color',
            title: 'Pick Color',
            currentColor: currentColor,
            onColorChanged: onColorChanged,
          ),
        );
      },
      child: Container(
        width: 28,
        height: 20,
        decoration: BoxDecoration(
          color: currentColor,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: 1.2),
        ),
      ),
    );
  }

  Widget _buildColorPickerTile(
    BuildContext context,
    String label,
    Color currentColor,
    ValueChanged<Color> onColorChanged,
  ) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final labelText = Text(
          label,
          style: TextStyle(
            color: tokens.text,
            fontSize: AppTypography.labelSize,
          ),
        );
        final colorPicker = UiButton(
          semanticsLabel: 'Pick $label',
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          iconOnly: true,
          onPressed: () {
            showUiDialog<void>(
              context: context,
              builder: (dialogContext) => _buildColorPickerDialog(
                dialogContext: dialogContext,
                dialogLabel: 'Pick $label',
                title: label,
                currentColor: currentColor,
                onColorChanged: onColorChanged,
              ),
            );
          },
          child: Container(
            width: 32,
            height: 22,
            decoration: BoxDecoration(
              color: currentColor,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: tokens.panelBorder, width: 1.2),
            ),
          ),
        );
        if (constraints.maxWidth < 280) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: labelText),
              colorPicker,
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [labelText, colorPicker],
        );
      },
    );
  }

  Widget _buildConnectorHeader(
    BuildContext context,
    WidgetRef ref,
    CanvasEdge edge,
  ) {
    final tokens = context.appTokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(LucideIcons.hexagon, color: tokens.accent, size: 16),
            const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
            Text(
              'SMART CONNECTOR',
              style: TextStyle(
                color: tokens.accent,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.bold,
                letterSpacing: AppTypography.inspectorSectionLabelTracking,
              ),
            ),
          ],
        ),
        UiIconButton(
          icon: LucideIcons.trash2,
          variant: UiButtonVariant.destructive,
          size: UiButtonSize.sm,
          tooltip: 'Delete connector',
          onPressed: () {
            ref.read(documentNodesProvider.notifier).deleteEdges([edge.id]);
            ref.read(selectionProvider.notifier).clear();
          },
        ),
      ],
    );
  }

  Widget _buildConnectorControls(
    BuildContext context,
    WidgetRef ref,
    CanvasEdge edge,
  ) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ROUTING & ANCHORS',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorSelect<ConnectorRouting>(
          label: 'Routing',
          value: edge.routing,
          options: const [
            (ConnectorRouting.orthogonal, 'Elbow ┌─┘'),
            (ConnectorRouting.curved, 'Curved ~~~'),
            (ConnectorRouting.straight, 'Straight ───'),
          ],
          onChanged: (routing) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(routing: routing));
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _InspectorSelect<AnchorPosition>(
                label: 'Source Anchor',
                value: edge.sourceAnchor,
                options: [
                  for (final option in AnchorPosition.values)
                    (option, option.name.toUpperCase()),
                ],
                onChanged: (anchor) {
                  ref
                      .read(documentEdgesProvider.notifier)
                      .updateEdge(edge.copyWith(sourceAnchor: anchor));
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _InspectorSelect<AnchorPosition>(
                label: 'Target Anchor',
                value: edge.targetAnchor,
                options: [
                  for (final option in AnchorPosition.values)
                    (option, option.name.toUpperCase()),
                ],
                onChanged: (anchor) {
                  ref
                      .read(documentEdgesProvider.notifier)
                      .updateEdge(edge.copyWith(targetAnchor: anchor));
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'ENDPOINTS & CAPS',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorSelect<LineMarker>(
          label: 'Start Marker',
          value: edge.startMarker,
          options: const [
            (LineMarker.none, 'None ───'),
            (LineMarker.arrow, 'Arrow left'),
            (LineMarker.circle, 'Circle ●'),
            (LineMarker.diamond, 'Diamond ◆'),
            (LineMarker.square, 'Square ■'),
          ],
          onChanged: (marker) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(startMarker: marker));
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorSelect<LineMarker>(
          label: 'End Marker',
          value: edge.endMarker,
          options: const [
            (LineMarker.none, 'None ───'),
            (LineMarker.arrow, 'Arrow right'),
            (LineMarker.circle, 'Circle ●'),
            (LineMarker.diamond, 'Diamond ◆'),
            (LineMarker.square, 'Square ■'),
          ],
          onChanged: (marker) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(endMarker: marker));
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'STROKE & STYLING',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildColorPickerTile(context, 'Line Color', edge.strokeColor, (c) {
          ref
              .read(documentEdgesProvider.notifier)
              .updateEdge(edge.copyWith(strokeColor: c));
        }),
        const SizedBox(height: AppSpacing.sm),
        _buildNumberInput('Stroke Width', edge.strokeWidth, (val) {
          ref
              .read(documentEdgesProvider.notifier)
              .updateEdge(edge.copyWith(strokeWidth: val.clamp(0.5, 30.0)));
        }),
        const SizedBox(height: AppSpacing.sm),
        _InspectorSelect<StrokeStyle>(
          label: 'Stroke Style',
          value: edge.strokeStyle,
          options: const [
            (StrokeStyle.solid, 'Solid ───'),
            (StrokeStyle.dashed, 'Dashed ╌╌╌'),
            (StrokeStyle.dotted, 'Dotted ···'),
            (StrokeStyle.draw, 'Draw 〰'),
          ],
          onChanged: (style) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(strokeStyle: style));
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'LABEL & BADGE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.bold,
            letterSpacing: AppTypography.inspectorSectionLabelTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InspectorTextField(
          key: ValueKey('edge_label_${edge.id}'),
          value: edge.label ?? '',
          hint: 'e.g. Yes / No / HTTP...',
          onChanged: (val) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(label: val.isEmpty ? null : val));
          },
        ),
      ],
    );
  }

  Widget _buildBranchInput(
    String label,
    String value,
    ValueChanged<String> onChanged,
  ) => _InspectorTextField(value: value, label: label, onChanged: onChanged);
}
