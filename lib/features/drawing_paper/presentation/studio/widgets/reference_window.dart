import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/color_harmony_service.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class _MoveReferenceWindowIntent extends Intent {
  const _MoveReferenceWindowIntent(this.offset);

  final Offset offset;
}

class ReferenceWindowView extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const ReferenceWindowView({super.key, required this.initialPayload});

  @override
  ConsumerState<ReferenceWindowView> createState() =>
      _ReferenceWindowViewState();
}

class _ReferenceWindowViewState extends ConsumerState<ReferenceWindowView> {
  static const double _keyboardMoveStep = 10;
  bool _eyedropperMode = false;
  String? _cachedBase64;
  Uint8List? _cachedBytes;
  img.Image? _cachedDecoded;

  void _syncImageCache(String? base64Data) {
    if (base64Data == _cachedBase64) return;
    _cachedBase64 = base64Data;
    if (base64Data == null || base64Data.isEmpty) {
      _cachedBytes = null;
      _cachedDecoded = null;
      return;
    }
    try {
      final bytes = base64Decode(base64Data);
      _cachedBytes = bytes;
      _cachedDecoded = img.decodeImage(bytes);
    } catch (_) {
      _cachedBytes = null;
      _cachedDecoded = null;
    }
  }

  Future<void> _pickReferencePhoto(
    DrawingStudioNotifier notifier,
    ReferenceImageConfig refCfg,
  ) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    if (bytes.isEmpty) return;
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      if (mounted) {
        showUiToast(
          context,
          'Could not decode reference image.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    notifier.updateReferenceConfig(
      refCfg.copyWith(imageDataBase64: base64Encode(bytes), zoom: 1.0),
    );
  }

  void _sampleColorAt(
    Offset localPos,
    Size boxSize,
    double zoom,
    DrawingStudioNotifier notifier,
  ) {
    final decoded = _cachedDecoded;
    if (decoded == null || boxSize.width <= 0 || boxSize.height <= 0) return;

    // Account for BoxFit.contain + centered zoom transform.
    final imgAspect = decoded.width / decoded.height;
    final boxAspect = boxSize.width / boxSize.height;
    final double fitW;
    final double fitH;
    if (imgAspect > boxAspect) {
      fitW = boxSize.width;
      fitH = boxSize.width / imgAspect;
    } else {
      fitH = boxSize.height;
      fitW = boxSize.height * imgAspect;
    }
    final scaledW = fitW * zoom;
    final scaledH = fitH * zoom;
    final left = (boxSize.width - scaledW) * 0.5;
    final top = (boxSize.height - scaledH) * 0.5;
    final u = ((localPos.dx - left) / scaledW).clamp(0.0, 0.9999);
    final v = ((localPos.dy - top) / scaledH).clamp(0.0, 0.9999);

    final px = (u * decoded.width).floor().clamp(0, decoded.width - 1);
    final py = (v * decoded.height).floor().clamp(0, decoded.height - 1);
    final pixel = decoded.getPixel(px, py);
    final sampled = Color.fromARGB(
      255,
      pixel.r.toInt().clamp(0, 255),
      pixel.g.toInt().clamp(0, 255),
      pixel.b.toInt().clamp(0, 255),
    );
    notifier.setPrimaryColor(sampled);
    final hex =
        '#${sampled.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    if (mounted) {
      showUiToast(context, 'Sampled reference color $hex.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final refCfg = state.payload.referenceConfig;
    final tokens = context.appTokens;
    _syncImageCache(refCfg.imageDataBase64);

    if (!refCfg.visible) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = refCfg.width.clamp(0.0, constraints.maxWidth).toDouble();
        final height = refCfg.height
            .clamp(0.0, constraints.maxHeight)
            .toDouble();
        final maxX = constraints.maxWidth - width;
        final maxY = constraints.maxHeight - height;
        final position = Offset(
          refCfg.x.clamp(0.0, maxX).toDouble(),
          refCfg.y.clamp(0.0, maxY).toDouble(),
        );

        void moveBy(Offset delta) {
          final latest = ref
              .read(drawingStudioProviderFamily(widget.initialPayload))
              .payload
              .referenceConfig;
          final currentX = latest.x.clamp(0.0, maxX).toDouble();
          final currentY = latest.y.clamp(0.0, maxY).toDouble();
          notifier.updateReferenceConfig(
            latest.copyWith(
              x: (currentX + delta.dx).clamp(0.0, maxX).toDouble(),
              y: (currentY + delta.dy).clamp(0.0, maxY).toDouble(),
            ),
          );
        }

        return SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: position.dx,
                top: position.dy,
                child: UiSurface(
                  key: const ValueKey('drawing-reference-window'),
                  padding: EdgeInsets.zero,
                  bordered: false,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GestureDetector(
                          onPanUpdate: (details) => moveBy(details.delta),
                          child: FocusableActionDetector(
                            shortcuts: {
                              SingleActivator(
                                LogicalKeyboardKey.arrowLeft,
                              ): const _MoveReferenceWindowIntent(
                                Offset(-_keyboardMoveStep, 0),
                              ),
                              SingleActivator(
                                LogicalKeyboardKey.arrowRight,
                              ): const _MoveReferenceWindowIntent(
                                Offset(_keyboardMoveStep, 0),
                              ),
                              SingleActivator(
                                LogicalKeyboardKey.arrowUp,
                              ): const _MoveReferenceWindowIntent(
                                Offset(0, -_keyboardMoveStep),
                              ),
                              SingleActivator(
                                LogicalKeyboardKey.arrowDown,
                              ): const _MoveReferenceWindowIntent(
                                Offset(0, _keyboardMoveStep),
                              ),
                            },
                            actions: <Type, Action<Intent>>{
                              _MoveReferenceWindowIntent:
                                  CallbackAction<_MoveReferenceWindowIntent>(
                                    onInvoke: (intent) {
                                      moveBy(intent.offset);
                                      return intent;
                                    },
                                  ),
                            },
                            child: Semantics(
                              container: true,
                              label:
                                  'Reference window. Use arrow keys to move.',
                              focusable: true,
                              child: Container(
                                key: const ValueKey(
                                  'drawing-reference-window-drag-handle',
                                ),
                                height: AppControlSize.minimumHitTarget,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.panelElevated,
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(tokens.controlRadius),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      shadcn.LucideIcons.copy,
                                      size: AppIconSize.compact,
                                      color: tokens.info,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        'REFERENCE (PIP)',
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall!
                                            .copyWith(
                                              color: tokens.text,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: AppTypography
                                                  .overlineTracking,
                                            ),
                                      ),
                                    ),
                                    UiIconButton(
                                      icon: shadcn.LucideIcons.x,
                                      tooltip: 'Close reference window',
                                      size: UiButtonSize.sm,
                                      onPressed: () =>
                                          notifier.updateReferenceConfig(
                                            refCfg.copyWith(visible: false),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: ColoredBox(
                            color: tokens.canvas,
                            child: _cachedBytes == null
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(
                                        AppSpacing.xs,
                                      ),
                                      child: Text(
                                        'Load a reference photo to view & color-pick.',
                                        textAlign: TextAlign.center,
                                        style: AppTypography.bodySmall(
                                          context,
                                          color: tokens.textMuted,
                                        ),
                                      ),
                                    ),
                                  )
                                : LayoutBuilder(
                                    builder: (ctx, imgConstraints) {
                                      final boxSize = Size(
                                        imgConstraints.maxWidth,
                                        imgConstraints.maxHeight,
                                      );
                                      return SizedBox.expand(
                                        child: GestureDetector(
                                          key: const ValueKey(
                                            'ref-image-surface',
                                          ),
                                          behavior: HitTestBehavior.opaque,
                                          onTapUp: _eyedropperMode
                                              ? (details) => _sampleColorAt(
                                                  details.localPosition,
                                                  boxSize,
                                                  refCfg.zoom,
                                                  notifier,
                                                )
                                              : null,
                                          child: ClipRect(
                                            child: ColorFiltered(
                                              colorFilter: refCfg.grayscale
                                                  ? ColorHarmonyService
                                                        .grayscaleValueCheckFilter
                                                  : const ColorFilter.mode(
                                                      Colors.transparent,
                                                      BlendMode.dst,
                                                    ),
                                              child: Transform.scale(
                                                scale: refCfg.zoom.clamp(
                                                  0.5,
                                                  4.0,
                                                ),
                                                child: Image.memory(
                                                  _cachedBytes!,
                                                  fit: BoxFit.contain,
                                                  gaplessPlayback: true,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        Container(
                          height: 30,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.panelElevated,
                            border: Border(
                              top: BorderSide(
                                color: tokens.panelBorder,
                                width: AppBorder.thin,
                              ),
                            ),
                            borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(tokens.controlRadius),
                            ),
                          ),
                          child: Row(
                            children: [
                              _RefHeaderIconButton(
                                key: const ValueKey('ref-load-photo-btn'),
                                icon: shadcn.LucideIcons.imagePlus,
                                tooltip: 'Load reference photo',
                                onPressed: () =>
                                    _pickReferencePhoto(notifier, refCfg),
                              ),
                              _RefHeaderIconButton(
                                key: const ValueKey('ref-eyedropper-btn'),
                                icon: shadcn.LucideIcons.pipette,
                                tooltip: _eyedropperMode
                                    ? 'Eyedropper active (tap image to sample)'
                                    : 'Pick color from reference',
                                active: _eyedropperMode,
                                onPressed: () => setState(
                                  () => _eyedropperMode = !_eyedropperMode,
                                ),
                              ),
                              _RefHeaderIconButton(
                                key: const ValueKey('ref-grayscale-btn'),
                                icon: shadcn.LucideIcons.contrast,
                                tooltip: 'Toggle grayscale value check',
                                active: refCfg.grayscale,
                                onPressed: () => notifier.updateReferenceConfig(
                                  refCfg.copyWith(grayscale: !refCfg.grayscale),
                                ),
                              ),
                              const Spacer(),
                              if (_cachedBytes != null) ...[
                                _RefHeaderIconButton(
                                  icon: shadcn.LucideIcons.minus,
                                  tooltip: 'Zoom out reference',
                                  onPressed: () =>
                                      notifier.updateReferenceConfig(
                                        refCfg.copyWith(
                                          zoom: (refCfg.zoom - 0.25).clamp(
                                            0.5,
                                            4.0,
                                          ),
                                        ),
                                      ),
                                ),
                                Text(
                                  '${(refCfg.zoom * 100).round()}%',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        fontSize: 10,
                                        color: tokens.text,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                _RefHeaderIconButton(
                                  icon: shadcn.LucideIcons.plus,
                                  tooltip: 'Zoom in reference',
                                  onPressed: () =>
                                      notifier.updateReferenceConfig(
                                        refCfg.copyWith(
                                          zoom: (refCfg.zoom + 0.25).clamp(
                                            0.5,
                                            4.0,
                                          ),
                                        ),
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RefHeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onPressed;

  const _RefHeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.active = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.control),
          onTap: onPressed,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: active ? tokens.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            child: Icon(
              icon,
              size: 13,
              color: active ? tokens.accentForeground : tokens.text,
            ),
          ),
        ),
      ),
    );
  }
}
