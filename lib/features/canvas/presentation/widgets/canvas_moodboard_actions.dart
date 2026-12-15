part of 'canvas_editor_surface.dart';

extension _MoodboardActions on _CanvasEditorSurfaceState {
  bool _currentBoard(CanvasNode board) {
    if (!mounted) return false;
    final current = ref
        .read(documentNodesProvider)
        .where((n) => n.id == board.id)
        .firstOrNull;
    return current != null &&
        _boardEditable(current) &&
        identical(current.payload, board.payload);
  }

  Future<void> _addToMoodboard(CanvasNode board, CanvasTool? choice) async {
    _previewBoard.value = null;
    if (!_currentBoard(board)) return;
    final tool =
        choice ??
        await chooseMoodboardTool(
          context,
          onCopy: () => _copyCanvasItem(board),
        );
    if (tool == null || !_currentBoard(board) || _stackiBlocksCreation(tool)) {
      return;
    }
    final p = board.payload as NestedBoardPayload;
    // Leave room for legacy boards whose children were placed by hand.
    final right = p.subNodes.fold<double>(
      0,
      (x, n) => math.max(x, n.bounds.right),
    );
    final pos = Offset(right + 320, 260);
    if (tool == CanvasTool.videoCard || tool == CanvasTool.audioCard) {
      await _pickBoardMedia(board, tool, pos);
    } else {
      await _spawnNodeAt(tool, pos, board: board);
    }
  }

  Future<void> _copyCanvasItem(CanvasNode board) async {
    if (!_currentBoard(board)) return;
    final nodes = ref.read(documentNodesProvider);
    final parents = {
      for (final n in nodes)
        if (n.parentId != null) n.parentId,
    };
    final candidates = nodes
        .where(
          (n) =>
              n.visible &&
              !n.locked &&
              n.pageId == board.pageId &&
              !parents.contains(n.id) &&
              n.parentId == null &&
              n.variantOfNodeId == null &&
              n.mermaidSourceId == null &&
              n.prototypeInteractions.isEmpty &&
              n.pins.isEmpty &&
              n.payload.hotspotTargetFrameId == null &&
              n.payload is! GroupPayload &&
              n.payload is! NestedBoardPayload &&
              n.payload is! MermaidPayload,
        )
        .toList();
    final item = await showModalBottomSheet<CanvasNode>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: candidates.isEmpty
            ? const Center(child: Text('No standalone items on this page'))
            : ListView.builder(
                itemCount: candidates.length,
                itemBuilder: (context, index) {
                  final n = candidates[index];
                  return ListTile(
                    leading: SizedBox.square(
                      dimension: AppControlSize.touch,
                      child: MoodboardThumbnail(n, _imageCache),
                    ),
                    title: Text(
                      moodboardItemTitle(n),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(CanvasNodeToolMetadata.labelForNode(n)),
                    onTap: () => Navigator.pop(context, n),
                  );
                },
              ),
      ),
    );
    if (item == null ||
        !_currentBoard(board) ||
        !ref.read(documentNodesProvider).contains(item)) {
      return;
    }
    final p = board.payload as NestedBoardPayload;
    final right = p.subNodes.fold<double>(
      0,
      (x, n) => math.max(x, n.bounds.right),
    );
    final copy = item.copyWith(
      id: const Uuid().v4(),
      pageId: null,
      x: right + AppSpacing.xl,
      y: AppSpacing.xl,
      payload: item.payload.clone(),
    );
    _boardUpdate(board, p.copyWith(subNodes: [...p.subNodes, copy]));
  }

  Future<void> _pickBoardMedia(
    CanvasNode board,
    CanvasTool tool,
    Offset pos,
  ) async {
    final generation = ++_artifactOperationGeneration;
    final projectId = widget.projectId;
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    bool current() =>
        _isArtifactOperationCurrent(
          generation: generation,
          projectId: projectId,
          accountId: accountId,
        ) &&
        _currentBoard(board);
    final picker = AssetService(sync);
    final video = tool == CanvasTool.videoCard;
    final picked = await (video
        ? picker.pickVideo(projectId: projectId)
        : picker.pickAudio(projectId: projectId));
    if (picked == null || !current()) return;
    final bytes = picked.bytes;
    final mime = video
        ? inferAssetMimeType(picked.name, fallback: 'video/mp4')
        : _audioMimeTypeForFileName(picked.name);
    String? reference;
    try {
      if (bytes != null && bytes.isNotEmpty) {
        if (video) {
          reference = validVideoArtifactReference(
            (await _videoArtifactStore.save(
              bytes,
              fileName: picked.name,
            )).reference,
          );
        } else if (assetBytesMatchMimeSignature(bytes, mime)) {
          reference = _validDurableMediaReference(
            (await _mediaArtifactStore.save(
              bytes,
              kind: MediaArtifactKind.original,
              mimeType: mime,
              checksum: mediaArtifactChecksum(bytes),
              fileName: picked.name,
              storagePolicy: MediaStoragePolicy.durable,
            )).reference,
          );
        }
      }
    } on Exception catch (error) {
      if (mounted) {
        showUiToast(
          context,
          'Could not save media (${error.runtimeType}).',
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    if (!mounted || !current()) return;
    final path = _validatedFileStoragePath(picked.storagePath);
    final id = const Uuid().v4();
    final asset = buildDocumentAsset(
      id: id,
      kind: video ? DocumentAssetKind.video : DocumentAssetKind.audio,
      name: picked.name,
      mimeType: mime,
      artifactReference: reference,
      storagePath: path,
      declaredSize: picked.size,
      bytes: bytes,
    );
    if (asset == null || (reference == null && path == null)) {
      showUiToast(
        context,
        'Unsupported media file.',
        variant: UiToastVariant.error,
      );
      return;
    }
    final item = CanvasNode(
      id: id,
      type: video ? NodeType.videoCard : NodeType.audioCard,
      x: pos.dx - 120,
      y: pos.dy - 75,
      width: 240,
      height: video ? 150 : 70,
      payload: video
          ? VideoPayload(
              title: picked.name,
              assetId: id,
              videoArtifactReference: reference,
              storagePath: path,
            )
          : AudioPayload(
              trackName: picked.name,
              assetId: id,
              audioArtifactReference: reference,
              storagePath: path,
            ),
    );
    final manifest = ref.read(documentAssetsProvider);
    publishDocumentAssetAndNode(
      originalManifest: manifest,
      committedManifest: manifest.upsert(asset),
      setManifest: (m) =>
          ref.read(documentAssetsProvider.notifier).setManifest(m),
      publishNode: () => _openMoodboardItem(board, item, creating: true),
    );
  }

  void _openMoodboardItem(
    CanvasNode board,
    CanvasNode item, {
    bool creating = false,
  }) {
    _previewBoard.value = null;
    final payload = item.payload;
    if (!creating && payload is VideoPayload) {
      _openVideoPlayer(item);
      return;
    }
    if (!creating && payload is AudioPayload) {
      _openAudioPlayer(item);
      return;
    }
    if (!_currentBoard(board) || item.locked) {
      if (!creating) unawaited(_presentBoard(board));
      return;
    }
    var snapshot = board;
    var append = creating;
    // A document editor can save several drafts in one session. Advance the
    // snapshot only after our own write so concurrent edits are never lost.
    void save(NodePayload value) {
      final p = snapshot.payload as NestedBoardPayload;
      final children = p.subNodes.toList();
      final updated = item.copyWith(
        payload: value,
        name: value is DocumentPayload ? value.title : item.name,
      );
      if (append) {
        children.add(updated);
      } else {
        final index = children.indexWhere((n) => n.id == item.id);
        if (index < 0 || children[index].locked) return;
        children[index] = updated;
      }
      final next = p.copyWith(subNodes: children);
      if (!_boardUpdate(snapshot, next)) {
        if (mounted) {
          showUiToast(
            context,
            'Moodboard changed. Reopen it to edit.',
            variant: UiToastVariant.error,
          );
        }
        return;
      }
      snapshot = snapshot.copyWith(payload: next);
      append = false;
    }

    if (payload is SketchCardPayload) {
      unawaited(
        _openDockedEditorPanel<void>(
          title: 'Drawing',
          icon: LucideIcons.penTool,
          builder: (_) => SketchCardEditorDialog(node: item, onSave: save),
        ),
      );
    } else if (payload is MapPayload) {
      unawaited(
        _openDockedEditorPanel<void>(
          title: 'Map',
          icon: LucideIcons.map,
          preferredWidth: 760,
          preferredHeight: 500,
          builder: (_) =>
              MapViewerScreen(initialPayload: payload, onSaveAndExit: save),
        ),
      );
    } else if (payload is DocumentPayload) {
      unawaited(
        _openDockedEditorPanel<void>(
          title: 'Docs',
          icon: LucideIcons.fileText,
          preferredWidth: 780,
          preferredHeight: 520,
          builder: (_) => DocumentEditorScreen(
            initialPayload: payload,
            onSave: save,
            onSaveAndExit: save,
          ),
        ),
      );
    } else if (payload is StickyNotePayload && payload.blocks == null) {
      var text = creating ? '' : payload.text;
      unawaited(
        showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Notes'),
            content: TextFormField(
              initialValue: text,
              autofocus: true,
              minLines: 4,
              maxLines: 10,
              onChanged: (value) => text = value,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (text.trim().isEmpty) return;
                  save(payload.copyWith(text: text));
                  Navigator.pop(context);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
    } else if (creating &&
        (payload is ImagePayload ||
            payload is VideoPayload ||
            payload is AudioPayload ||
            payload is Model3DPayload)) {
      save(payload);
    } else {
      if (creating) save(payload);
      if (append || !_currentBoard(snapshot)) return;
      unawaited(
        showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            clipBehavior: Clip.antiAlias,
            insetPadding: const EdgeInsets.all(AppSpacing.xl),
            child: NestedBoardEditorHost(
              node: snapshot,
              focusItemId: item.id,
              onSave: (updated) {
                if (_boardUpdate(snapshot, updated.payload)) snapshot = updated;
              },
            ),
          ),
        ),
      );
    }
  }
}
