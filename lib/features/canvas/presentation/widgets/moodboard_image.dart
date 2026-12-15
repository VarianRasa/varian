part of 'moodboard_explorer.dart';

/// Count coarse RGB buckets and keep the most common distinct averages.
List<Color> moodboardColors(Uint8List pixels) {
  final bins = <int, List<int>>{};
  for (int i = 0; i + 3 < pixels.length; i += 4) {
    if (pixels[i + 3] < 160) continue;
    final r = pixels[i], g = pixels[i + 1], b = pixels[i + 2];
    final key = (r >> 5) * 64 + (g >> 5) * 8 + (b >> 5);
    final bin = bins.putIfAbsent(key, () => [0, 0, 0, 0]);
    bin[0]++;
    bin[1] += r;
    bin[2] += g;
    bin[3] += b;
  }
  final sorted = bins.values.toList()..sort((a, b) => b[0].compareTo(a[0]));
  final picked = <Color>[];
  for (final bin in sorted) {
    if (bin[0] < sorted.first[0] * .01) break;
    final c = Color.fromARGB(
      255,
      bin[1] ~/ bin[0],
      bin[2] ~/ bin[0],
      bin[3] ~/ bin[0],
    );
    if (picked.any(
      (a) =>
          math.pow(a.r - c.r, 2) +
              math.pow(a.g - c.g, 2) +
              math.pow(a.b - c.b, 2) <
          .032,
    )) {
      continue;
    }
    picked.add(c);
    if (picked.length == 6) break;
  }
  return picked;
}

Future<List<Color>> _sample(ui.Image image) async {
  const rect = Rect.fromLTWH(0, 0, 56, 56);
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    rect,
    Paint()..filterQuality = FilterQuality.none,
  );
  final picture = recorder.endRecording();
  ui.Image? sample;
  try {
    sample = await picture.toImage(56, 56);
    final bytes = await sample.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return bytes == null
        ? []
        : moodboardColors(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
  } finally {
    sample?.dispose();
    picture.dispose();
  }
}

class BoardImage extends StatefulWidget {
  const BoardImage({
    super.key,
    required this.payload,
    required this.cache,
    this.detail = false,
    this.onEdit,
    this.onDelete,
    this.onDuplicate,
    this.bytesLoader,
    this.heroTag,
  });
  final ImagePayload payload;
  final CanvasImageCache cache;
  final bool detail;
  final ValueChanged<ImagePayload>? onEdit;
  final VoidCallback? onDelete, onDuplicate;

  /// Shared-element Hero tag for the photo in detail mode. When non-null
  /// and [detail] is true, the photo is wrapped in a [Hero] so the
  /// tray/collage thumbnail can fly into it. Null (the default, and the
  /// explorer path) builds no Hero endpoint.
  final Object? heroTag;

  /// Test seam: supplies the original encoded bytes for the detail-only
  /// metadata fetch. Null (the default) uses `cache.loadImageBytes`.
  final Future<Uint8List?> Function(ImagePayload)? bytesLoader;
  @override
  State<BoardImage> createState() => _BoardImageState();
}

class _BoardImageState extends State<BoardImage> {
  /// Process-wide so re-opening a photo does not refetch its bytes.
  static final MoodboardMetadataCache _metadataCache = MoodboardMetadataCache();

  ui.Image? image;
  Future<List<Color>>? colors;

  /// Resolved palette from the [colors] future, cached for the pill's
  /// copy-dominant-HEX button so it enables exactly when the dots show.
  List<Color> _resolvedColors = const [];

  /// EXIF/ICC metadata parsed lazily from the original bytes (detail only).
  MoodboardImageMetadata? _fileMeta;

  /// Incremented on every [load]; stale async completions are dropped.
  int _loadGeneration = 0;
  String? get source {
    final p = widget.payload;
    return [
      p.imageArtifactReference,
      p.storagePath,
      p.localPath,
      p.url,
    ].whereType<String>().where((e) => e.isNotEmpty).firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    widget.cache.addListener(refresh);
    load();
  }

  @override
  void didUpdateWidget(BoardImage old) {
    super.didUpdateWidget(old);
    if (old.cache != widget.cache) {
      old.cache.removeListener(refresh);
      widget.cache.addListener(refresh);
    }
    if (old.cache != widget.cache ||
        old.payload != widget.payload ||
        old.detail != widget.detail ||
        old.bytesLoader != widget.bytesLoader) {
      load();
    }
  }

  @override
  void dispose() {
    widget.cache.removeListener(refresh);
    super.dispose();
  }

  void refresh() {
    final next = widget.cache.getImage(source);
    if (next != image) setState(() => assign(next));
  }

  void assign(ui.Image? value) {
    image = value;
    _resolvedColors = const [];
    colors = value != null && widget.detail ? _sample(value) : null;
    final future = colors;
    if (future != null) {
      _cacheResolvedColors(future);
    }
  }

  Future<void> _cacheResolvedColors(Future<List<Color>> future) async {
    try {
      final resolved = await future;
      if (!mounted || !identical(colors, future)) return;
      setState(() => _resolvedColors = resolved);
    } catch (_) {
      // Palette sampling is best-effort: a failed sample simply leaves
      // the copy button disabled and the dots absent.
    }
  }

  void load() {
    assign(widget.cache.getImage(source));
    final p = widget.payload;
    if (image == null) {
      widget.cache.requestImage(
        storagePath: p.storagePath,
        localPath: p.localPath,
        url: p.url,
        imageArtifactReference: p.imageArtifactReference,
      );
    }
    _loadFileMeta(p);
  }

  /// Detail-only lazy fetch of the original bytes for the DATE / COLOR
  /// PROFILE rows. Cache hits are synchronous (so a language rebuild still
  /// shows them); misses fetch off-frame and parse in an isolate. Completions
  /// are generation-guarded so a payload swap mid-flight drops stale results;
  /// rows simply stay absent when bytes are unavailable.
  void _loadFileMeta(ImagePayload p) {
    final generation = ++_loadGeneration;
    if (!widget.detail) {
      _fileMeta = null;
      return;
    }
    final key = moodboardAssetKey(p);
    if (key.isEmpty || key.startsWith('#')) {
      // No stable asset identity (empty key, or the degenerate '#<len>'
      // form when only byteLength is known): skip fetch/cache entirely so
      // an unkeyed payload can never inherit another photo's metadata.
      // Rows omit; SIZE may still show from `p.byteLength`.
      _fileMeta = null;
      return;
    }
    final cached = _metadataCache.get(key);
    if (cached != null) {
      _fileMeta = cached;
      return;
    }
    _fileMeta = null;
    _fetchFileMeta(p, key, generation);
  }

  Future<void> _fetchFileMeta(
    ImagePayload p,
    String key,
    int generation,
  ) async {
    try {
      final loader = widget.bytesLoader;
      final bytes = loader != null
          ? await loader(p)
          : await widget.cache.loadImageBytes(
              storagePath: p.storagePath,
              localPath: p.localPath,
              url: p.url,
              imageArtifactReference: p.imageArtifactReference,
            );
      if (bytes == null) return;
      final meta = await compute(parseMoodboardImageMetadata, bytes);
      _metadataCache.put(key, meta);
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _fileMeta = meta);
    } catch (_) {
      // Metadata is best-effort display data: never surface fetch/parse
      // failures beyond omitting the rows.
    }
  }

  /// Formats a byte length for the SIZE row: MB (whole units at >=10 MB,
  /// one decimal below) at >=1 MB, KB with one decimal otherwise.
  static String _formatSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1048576).toStringAsFixed(bytes >= 10 * 1048576 ? 0 : 1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }

  static const _monthAbbr = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  /// Formats a capture date as `15 AUG 2025`. Metadata values are data, not
  /// localized copy, so month names are fixed English abbreviations.
  static String _formatMetaDate(DateTime date) =>
      '${date.day} ${_monthAbbr[date.month - 1]} ${date.year}';

  Future<void> edit() async {
    final original = widget.payload;
    var title = original.caption ?? '',
        description = original.description ?? '';
    final apply = widget.onEdit;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(_label(context, 'Image details', 'Detail gambar')),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: title,
                onChanged: (v) => title = v,
                decoration: InputDecoration(
                  labelText: _label(context, 'Caption', 'Keterangan'),
                ),
              ),
              TextFormField(
                initialValue: description,
                onChanged: (v) => description = v,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: _label(context, 'Description', 'Deskripsi'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_label(context, 'Save', 'Simpan')),
          ),
        ],
      ),
    );
    if (mounted && ok == true && widget.onEdit != null) {
      apply?.call(
        original.copyWith(
          caption: title.trim(),
          description: description.trim(),
        ),
      );
    }
  }

  Future<void> remove() async {
    final action = widget.onDelete;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _label(
            context,
            'Remove image from moodboard?',
            'Hapus gambar dari moodboard?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_label(context, 'Remove', 'Hapus')),
          ),
        ],
      ),
    );
    if (mounted && ok == true && widget.onDelete != null) action?.call();
  }

  /// Copies the dominant (first) palette color's HEX to the clipboard.
  /// Falls back to awaiting the sampler future when the resolved cache
  /// has not landed yet (e.g. a tap faster than the dots).
  Future<void> copyDominantHex() async {
    var palette = _resolvedColors;
    if (palette.isEmpty && colors != null) {
      try {
        palette = await colors!;
      } catch (_) {
        palette = const [];
      }
    }
    if (palette.isEmpty) return;
    final hex =
        '#${palette.first.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    await Clipboard.setData(ClipboardData(text: hex));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(_label(context, 'Copied $hex', '$hex disalin'))),
      );
  }

  Future<void> download() async {
    final value = image;
    if (value == null) return;
    try {
      final png = await value.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted || value != image) return;
      if (png == null) throw StateError('PNG unavailable');
      await ExportFileSaver().save(
        fileName: 'moodboard.png',
        bytes: png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        mimeType: 'image/png',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _label(
                context,
                'Could not export image',
                'Gagal mengekspor gambar',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payload;
    final value = image;
    final fileMeta = _fileMeta;
    final effectiveByteLength = p.byteLength ?? fileMeta?.byteLength;
    if (value == null) {
      return Center(
        child: IconButton(
          tooltip: _label(context, 'Retry image', 'Muat ulang gambar'),
          icon: const Icon(Icons.broken_image_outlined),
          // In thumbnail (non-detail) mode the retry button sits inside
          // a tappable tray/collage item: excluding it from focus keeps
          // exactly one Tab stop per item (detail mode keeps it).
          focusNode: widget.detail ? null : FocusNode(canRequestFocus: false),
          onPressed: load,
        ),
      );
    }
    if (!widget.detail) return RawImage(image: value, fit: BoxFit.cover);
    final palette = FutureBuilder<List<Color>>(
      future: colors,
      builder: (context, state) => Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        // Explicit child nodes keep each dot its own button semantics
        // node (screen readers announce `Copy #RRGGBB` per swatch)
        // instead of merging the whole column into one ancestor block.
        children: [
          for (final c in state.data ?? <Color>[])
            Semantics(
              explicitChildNodes: true,
              container: true,
              child: _swatch(c),
            ),
        ],
      ),
    );
    final meta = DefaultTextStyle(
      style: TextStyle(
        fontFamily: AppTypography.primaryFamily,
        fontSize: 12,
        height: 1.6,
        color: context.appTokens.textMuted,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_label(context, 'RESOLUTION', 'RESOLUSI')),
          Text(
            '${value.width} × ${value.height}',
            style: TextStyle(color: context.appTokens.text),
          ),
          if (effectiveByteLength != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(_label(context, 'SIZE', 'UKURAN')),
            Text(_formatSize(effectiveByteLength)),
          ],
          if (p.mimeType != null) Text(p.mimeType!),
          if (fileMeta?.date != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(_label(context, 'DATE', 'TANGGAL')),
            Text(_formatMetaDate(fileMeta!.date!)),
          ],
          if (fileMeta?.colorProfile != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(_label(context, 'COLOR PROFILE', 'PROFIL WARNA')),
            Text(fileMeta!.colorProfile!),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text(_label(context, 'COLOR SPACE', 'RUANG WARNA')),
          Text(value.colorSpace.name),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 740;
        final width = math.max(
          1.0,
          math.min(
            wide ? c.maxWidth - 380 : c.maxWidth - 32,
            math.min(540.0, c.maxHeight * .68 * value.width / value.height),
          ),
        );
        Widget photo = SizedBox(
          width: width,
          height: math.min(
            c.maxHeight * .68,
            width * value.height / value.width,
          ),
          child: InteractiveViewer(
            maxScale: 6,
            child: RawImage(image: value, fit: BoxFit.contain),
          ),
        );
        // Shared-element flight into detail (tray/collage thumbnails carry
        // the matching tag). Hero inside the InteractiveViewer would fly
        // with the pan/zoom transform applied; wrapping outside keeps the
        // flight rect equal to the framed photo.
        final heroTag = widget.heroTag;
        if (heroTag != null) {
          photo = Hero(
            tag: heroTag,
            transitionOnUserGestures: true,
            child: photo,
          );
        }
        return Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Positioned.fill(
              bottom: 76,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (wide) ...[
                        // Palette dots column tight against the photo's
                        // left edge: a 56px column aligned top-right with
                        // an `sm` gap to the photo (parity §5.4).
                        SizedBox(
                          width: 56,
                          child: Align(
                            alignment: Alignment.topRight,
                            child: SizedBox(width: 56, child: palette),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      photo,
                      if (wide)
                        SizedBox(
                          width: 168,
                          child: Padding(
                            padding: const EdgeInsets.only(left: AppSpacing.xl),
                            child: meta,
                          ),
                        ),
                    ],
                  ),
                  Center(
                    child: SizedBox(
                      width: wide ? math.max(260, width) : c.maxWidth - 32,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!wide) ...[palette, meta],
                          if (p.caption?.isNotEmpty == true)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.xl,
                              ),
                              child: SelectableText(
                                p.caption!,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          if (p.description?.isNotEmpty == true)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.md,
                              ),
                              child: SelectableText(
                                p.description!,
                                style: const TextStyle(height: 1.55),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              child: Material(
                elevation: 5,
                color: context.appTokens.text,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: IconTheme(
                  data: IconThemeData(
                    color: context.appTokens.panel,
                    size: AppIconSize.large,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.onEdit != null)
                        IconButton(
                          color: context.appTokens.panel,
                          onPressed: edit,
                          tooltip: _label(
                            context,
                            'Image details',
                            'Detail gambar',
                          ),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      // Copy dominant HEX (parity §5.4): disabled until the
                      // sampler resolves a palette, never hidden — so the
                      // pill always reads edit/copy/download (+duplicate/
                      // delete under the standalone guard).
                      IconButton(
                        color: context.appTokens.panel,
                        onPressed: _resolvedColors.isEmpty
                            ? null
                            : copyDominantHex,
                        tooltip: _label(context, 'Copy HEX', 'Salin HEX'),
                        icon: const Icon(Icons.color_lens_outlined),
                      ),
                      // Spec §5.4 pill order: edit / copy-HEX / download /
                      // duplicate / delete.
                      IconButton(
                        color: context.appTokens.panel,
                        onPressed: download,
                        tooltip: _label(context, 'Download PNG', 'Unduh PNG'),
                        icon: const Icon(Icons.arrow_downward),
                      ),
                      if (widget.onDuplicate != null)
                        IconButton(
                          color: context.appTokens.panel,
                          onPressed: widget.onDuplicate,
                          tooltip: _label(context, 'Duplicate', 'Duplikat'),
                          icon: const Icon(Icons.copy_outlined),
                        ),
                      if (widget.onDelete != null)
                        IconButton(
                          color: context.appTokens.panel,
                          onPressed: remove,
                          tooltip: _label(context, 'Remove', 'Hapus'),
                          icon: const Icon(Icons.delete_outline),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _swatch(Color color) {
    final hex =
        '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    final copyLabel = _label(context, 'Copy $hex', 'Salin $hex');
    return Semantics(
      button: true,
      label: copyLabel,
      child: IconButton(
        tooltip: copyLabel,
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: hex));
          if (mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(_label(context, 'Copied $hex', '$hex disalin')),
                ),
              );
          }
        },
        icon: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: context.appTokens.panelBorder),
          ),
        ),
      ),
    );
  }
}
