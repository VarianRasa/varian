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
  });
  final ImagePayload payload;
  final CanvasImageCache cache;
  final bool detail;
  final ValueChanged<ImagePayload>? onEdit;
  final VoidCallback? onDelete, onDuplicate;
  @override
  State<BoardImage> createState() => _BoardImageState();
}

class _BoardImageState extends State<BoardImage> {
  ui.Image? image;
  Future<List<Color>>? colors;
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
        old.detail != widget.detail) {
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
    colors = value != null && widget.detail ? _sample(value) : null;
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
  }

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
    if (value == null) {
      return Center(
        child: IconButton(
          tooltip: _label(context, 'Retry image', 'Muat ulang gambar'),
          icon: const Icon(Icons.broken_image_outlined),
          onPressed: load,
        ),
      );
    }
    if (!widget.detail) return RawImage(image: value, fit: BoxFit.cover);
    final palette = FutureBuilder<List<Color>>(
      future: colors,
      builder: (context, state) =>
          Wrap(children: [for (final c in state.data ?? <Color>[]) _swatch(c)]),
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
          if (p.byteLength != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(_label(context, 'SIZE', 'UKURAN')),
            Text('${(p.byteLength! / 1024).toStringAsFixed(1)} KB'),
          ],
          if (p.mimeType != null) Text(p.mimeType!),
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
        final photo = SizedBox(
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
                      if (wide)
                        SizedBox(
                          width: 168,
                          child: Align(
                            alignment: Alignment.topRight,
                            child: SizedBox(width: 48, child: palette),
                          ),
                        ),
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
                      if (widget.onDuplicate != null)
                        IconButton(
                          color: context.appTokens.panel,
                          onPressed: widget.onDuplicate,
                          tooltip: _label(context, 'Duplicate', 'Duplikat'),
                          icon: const Icon(Icons.copy_outlined),
                        ),
                      IconButton(
                        color: context.appTokens.panel,
                        onPressed: download,
                        tooltip: _label(context, 'Download PNG', 'Unduh PNG'),
                        icon: const Icon(Icons.arrow_downward),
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
    return IconButton(
      tooltip: _label(context, 'Copy $hex', 'Salin $hex'),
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
    );
  }
}
