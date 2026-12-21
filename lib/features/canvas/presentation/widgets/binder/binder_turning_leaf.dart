import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb, SynchronousFuture;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:varian/domain/models/sticker_payload.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:varian/domain/models/binder_payload.dart';

import 'binder_cover_painter.dart';
import 'binder_scrap_painter.dart';

final _decodedPhotos = Expando<Uint8List>();

Uint8List? binderPhotoBytes(BinderScrap scrap) {
  final data = scrap.imageDataUrl;
  if (data == null || !data.startsWith('data:image/')) return null;
  try {
    return _decodedPhotos[scrap] ??= UriData.parse(data).contentAsBytes();
  } on FormatException {
    return null;
  }
}

bool binderIsCutout(BinderScrap scrap) =>
    scrap.kind == 'image_sticker' ||
    scrap.imageDataUrl?.startsWith('https://') == true;

/// Both faces resolve through Flutter's image cache so a turn can reuse
/// the exact frame already visible on the flat page.
ImageProvider? binderImage(BinderScrap scrap) {
  final source = scrap.imageDataUrl;
  if (source == null) return null;
  final bytes = binderPhotoBytes(scrap);
  if (bytes == null && !source.startsWith('https://')) return null;
  if (StickerPayload.looksLikeSvgUrl(source)) {
    return _BinderSvg(source, bytes);
  }
  final ImageProvider raster = bytes == null
      ? NetworkImage(source)
      : MemoryImage(bytes);
  return ResizeImage(
    raster,
    width: 640,
    height: 640,
    policy: ResizeImagePolicy.fit,
  );
}

class _BinderSvg extends ImageProvider<_BinderSvg> {
  final String source;
  final Uint8List? bytes;
  const _BinderSvg(this.source, this.bytes);

  @override
  Future<_BinderSvg> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_BinderSvg key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(key._render());

  Future<ImageInfo> _render() async {
    final loader = bytes == null
        ? SvgNetworkLoader(source)
        : SvgBytesLoader(bytes!);
    final info = await vg.loadPicture(loader, null);
    try {
      final size = info.size;
      if (size.isEmpty || !size.isFinite) {
        throw const FormatException('Invalid SVG dimensions');
      }
      final scale = 512 / size.longestSide;
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..scale(scale)
        ..drawPicture(info.picture);
      final picture = recorder.endRecording();
      try {
        return ImageInfo(
          image: await picture.toImage(
            (size.width * scale).ceil(),
            (size.height * scale).ceil(),
          ),
        );
      } finally {
        picture.dispose();
      }
    } finally {
      info.picture.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is _BinderSvg && other.source == source;
  @override
  int get hashCode => source.hashCode;
}

bool binderOverhangs(BinderScrap s, Size size, BinderPageSide side) {
  final edge = side == BinderPageSide.left ? s.x : 1 - s.x;
  return edge * size.width < s.baseWidth * s.scale / 2 ||
      math.min(s.y, 1 - s.y) * size.height < s.baseHeight * s.scale / 2;
}

/// One sheet connects the right side of one spread to the next left side.
/// Keep both sides textured for the whole turn, including direction changes.
class BinderTurningLeaf extends StatefulWidget {
  const BinderTurningLeaf({
    super.key,
    required this.front,
    required this.back,
    required this.progress,
  });

  final BinderPage front;
  final BinderPage back;
  final double progress;

  @override
  State<BinderTurningLeaf> createState() => _BinderTurningLeafState();
}

const _pad = 96.0;
const _density = 2.0;

class _BinderTurningLeafState extends State<BinderTurningLeaf> {
  final _photos = <String, ImageInfo>{};
  final _streams = <ImageStream, ImageStreamListener>{};
  ui.ImageShader? _front;
  ui.ImageShader? _back;
  Size? _size;

  @override
  void initState() {
    super.initState();
    _listenForPhotos();
  }

  @override
  void didUpdateWidget(BinderTurningLeaf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.front != widget.front || oldWidget.back != widget.back) {
      _clear();
      _listenForPhotos();
    }
  }

  void _listenForPhotos() {
    for (final scrap in [
      ...widget.front.scrapsOn(BinderPageSide.right),
      ...widget.back.scrapsOn(BinderPageSide.left),
    ]) {
      final provider = binderImage(scrap);
      if (provider == null) continue;
      final stream = provider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener(
        (image, sync) {
          _photos[scrap.id]?.dispose();
          _photos[scrap.id] = image;
          if (!sync) setState(_releaseTextures);
        },
        onError: (Object error, StackTrace? stack) {
          // The original paper frame is still available for unreadable photos.
          debugPrint('Binder could not decode a photo (${error.runtimeType}).');
        },
      );
      _streams[stream] = listener;
      stream.addListener(listener);
    }
  }

  void _releaseTextures() {
    _front?.dispose();
    _back?.dispose();
    _front = _back = null;
  }

  void _clear() {
    for (final entry in _streams.entries) {
      entry.key.removeListener(entry.value);
    }
    _streams.clear();
    for (final info in _photos.values) {
      info.dispose();
    }
    _photos.clear();
    _releaseTextures();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  ui.ImageShader _texture(Size size, BinderPage page, BinderPageSide side) {
    final recording = ui.PictureRecorder();
    final canvas = Canvas(recording)
      ..scale(_density)
      ..translate(_pad, _pad);
    final left = side == BinderPageSide.left;
    void paintScrap(BinderScrap s, {bool reverse = false}) {
      final w = s.baseWidth * s.scale;
      final h = s.baseHeight * s.scale;
      canvas.save();
      canvas.translate(
        (reverse ? 1 - s.x : s.x) * size.width,
        s.y * size.height,
      );
      canvas.rotate(reverse ? -s.rotation : s.rotation);
      canvas.translate(-w / 2, -h / 2);
      final cutout = binderIsCutout(s);
      if (!cutout) {
        BinderScrapPainter(
          scrap: s,
          isReverseSide: reverse,
        ).paint(canvas, Size(w, h));
      }
      final photo = _photos[s.id];
      if (photo != null && (!reverse || cutout)) {
        if (reverse) {
          canvas.translate(w, 0);
          canvas.scale(-1, 1);
        }
        // Uploaded stickers start in a square. Edge handles stretch that
        // square, including any transparent margins, just as on the flat page.
        final stretched = s.kind == 'image_sticker' && w != h && w > 0;
        if (stretched) canvas.scale(1, h / w);
        paintImage(
          canvas: canvas,
          rect: cutout
              ? Rect.fromLTWH(0, 0, w, stretched ? w : h)
              : Rect.fromLTWH(w * .08, h * .065, w * .84, h * .68),
          image: photo.image,
          opacity: reverse ? .5 : 1,
          fit: cutout ? BoxFit.contain : BoxFit.cover,
        );
      }
      canvas.restore();
    }

    if (left) {
      for (final s in widget.front.scrapsOn(BinderPageSide.right)) {
        if (binderOverhangs(s, size, BinderPageSide.right)) {
          paintScrap(s, reverse: true);
        }
      }
    }
    BinderPaperGrainPainter(
      paperColor: page.paperColor,
      isLeftPage: left,
    ).paint(canvas, size);
    for (final s in page.scrapsOn(side)) {
      paintScrap(s);
    }
    final picture = recording.endRecording();
    final texture = picture.toImageSync(
      ((size.width + 2 * _pad) * _density).ceil(),
      ((size.height + 2 * _pad) * _density).ceil(),
    );
    picture.dispose();
    // CanvasKit releases the source image with the shader. Native engines
    // retain their own reference and let us release the Dart handle here.
    final shader = ui.ImageShader(
      texture,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.medium,
    );
    if (!kIsWeb) texture.dispose();
    return shader;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, constraints) {
        final size = Size(constraints.maxWidth / 2, constraints.maxHeight);
        if (_size != size) {
          _releaseTextures();
          _size = size;
        }
        return CustomPaint(
          painter: _CurlPainter(
            widget.progress,
            _front ??= _texture(size, widget.front, BinderPageSide.right),
            _back ??= _texture(size, widget.back, BinderPageSide.left),
          ),
        );
      },
    );
  }
}

class _CurlPainter extends CustomPainter {
  const _CurlPainter(this.t, this.front, this.back);

  final double t;
  final ui.ImageShader front;
  final ui.ImageShader back;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / 2;
    final h = size.height;
    final angle = math.pi * t;
    final lift = math.sin(angle);
    final edge = w * math.cos(angle);
    canvas.save();
    canvas.translate(w, h / 2);
    final shadow = Path()
      ..moveTo(0, -h / 2)
      ..lineTo(edge - w * .42 * lift, -h * (.5 - lift * .16))
      ..lineTo(edge - w * .42 * lift, h * .5)
      ..lineTo(0, h / 2)
      ..close();
    canvas.save();
    canvas.clipRect(
      Rect.fromCenter(center: Offset.zero, width: 2 * w, height: h),
    );
    canvas.drawPath(
      shadow,
      Paint()
        ..color = Colors.black.withValues(alpha: .32 * lift)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 + lift * 9),
    );
    canvas.restore();

    // Integrate the tangent along the paper so the length stays constant.
    // The spine leads and the free edge trails. Adjacent strips share vertices.
    const steps = 36;
    final step = w / steps;
    final extra = (_pad / step).ceil();
    // Include the part of a sticker that crosses the gutter. Its extension
    // follows the tangent at the spine without shifting the hinge itself.
    final rootAngle = angle + .58 * lift;
    var x = -extra * step * math.cos(rootAngle);
    var z = -extra * step * math.sin(rootAngle);
    var positions = <Offset>[];
    var uv = <Offset>[];
    var colors = <Color>[];
    bool? reverse;
    void flush() {
      if (positions.length < 4) return;
      final vertices = ui.Vertices(
        ui.VertexMode.triangleStrip,
        positions,
        textureCoordinates: uv,
        colors: colors,
      );
      final shader = reverse! ? back : front;
      canvas.drawVertices(
        vertices,
        BlendMode.modulate,
        Paint()..shader = shader,
      );
      vertices.dispose();
      positions = [];
      uv = [];
      colors = [];
    }

    void column(double distance, double px, double depth, bool backSide) {
      final perspective = 1 / (1 - depth / (w * 6.2));
      final shift = -depth * .035;
      final u = (_pad + (backSide ? w - distance : distance)) * _density;
      final shade =
          (255 - 85 * lift * (.55 + .45 * math.cos(distance / w * math.pi)))
              .round();
      final color = Color.fromARGB(
        255,
        shade,
        shade,
        math.min(255, shade + (lift * 7).round()),
      );
      for (final y in [-_pad, h + _pad]) {
        positions.add(
          Offset(px * perspective, (y - h / 2) * perspective + shift),
        );
        uv.add(Offset(u, (y + _pad) * _density));
        colors.add(color);
      }
    }

    for (var i = -extra; i < steps + extra; i++) {
      final fraction = ((i + .5) / steps).clamp(0.0, 1.0);
      final tangent = angle + .58 * lift * (1 - 2 * fraction);
      final nextX = x + step * math.cos(tangent);
      final nextZ = z + step * math.sin(tangent);
      final backSide =
          nextX / (1 - nextZ / (6.2 * w)) < x / (1 - z / (6.2 * w));
      if (reverse != backSide) {
        flush();
        reverse = backSide;
        column(i * step, x, z, backSide);
      }
      x = nextX;
      z = nextZ;
      column((i + 1) * step, x, z, backSide);
    }
    flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CurlPainter old) =>
      t != old.t || front != old.front || back != old.back;
}
