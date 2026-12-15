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
    _insertMoodboardItem(board, copy, copying: true);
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
      publishNode: () => _insertMoodboardItem(board, item),
    );
  }

  void _insertMoodboardItem(
    CanvasNode board,
    CanvasNode item, {
    bool copying = false,
  }) {
    final payload = board.payload as NestedBoardPayload;
    final next = payload.copyWith(subNodes: [...payload.subNodes, item]);
    if (_boardUpdate(board, next)) {
      _openMoodboardItem(
        board.copyWith(payload: next),
        item,
        editTextOnOpen: !copying,
      );
    }
  }

  void _openMoodboardItem(
    CanvasNode board,
    CanvasNode item, {
    bool editTextOnOpen = false,
  }) {
    _previewBoard.value = null;
    if (!_currentBoard(board)) {
      if (mounted) unawaited(_presentBoard(board));
      return;
    }
    var snapshot = board;
    final container = ProviderScope.containerOf(context);
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(AppSpacing.xl),
          child: UncontrolledProviderScope(
            container: container,
            child: Consumer(
              builder: (context, ref, _) {
                // The embedded canvas owns a local document. Stop editing if a
                // collaborator removes, replaces or locks the parent document.
                final current = ref
                    .watch(documentNodesProvider)
                    .where((n) => n.id == board.id)
                    .firstOrNull;
                if (current == null ||
                    !current.visible ||
                    !_boardEditable(current) ||
                    !identical(current.payload, snapshot.payload)) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(AppSpacing.xl),
                        child: Text('Item unavailable'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Done'),
                      ),
                    ],
                  );
                }
                return NestedBoardEditorHost(
                  node: snapshot,
                  focusItemId: item.id,
                  editTextOnOpen: editTextOnOpen,
                  onSave: (updated) {
                    if (_boardUpdate(snapshot, updated.payload)) {
                      snapshot = updated;
                    }
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
