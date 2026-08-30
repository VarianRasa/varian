import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class ReferenceWindowView extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const ReferenceWindowView({super.key, required this.initialPayload});

  @override
  ConsumerState<ReferenceWindowView> createState() =>
      _ReferenceWindowViewState();
}

class _ReferenceWindowViewState extends ConsumerState<ReferenceWindowView> {
  Offset _pos = const Offset(20, 100);
  final double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final refCfg = state.payload.referenceConfig;
    final tokens = context.theme.appTokens;

    if (!refCfg.visible) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }

    return Positioned(
      left: _pos.dx,
      top: _pos.dy,
      child: GestureDetector(
        onPanUpdate: (details) => setState(() => _pos += details.delta),
        child: UiSurface(
          padding: EdgeInsets.zero,
          color: tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          child: SizedBox(
            width: refCfg.width,
            height: refCfg.height,
            child: Column(
              children: [
                Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(tokens.controlRadius),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.picture_in_picture_alt,
                        size: 14,
                        color: tokens.info,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'REFERENCE (PIP)',
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .5,
                        ),
                      ),
                      const Spacer(),
                      UiIconButton(
                        icon: Icons.close,
                        tooltip: 'Close reference window',
                        size: FButtonSizeVariant.sm,
                        onPressed: () => notifier.updateReferenceConfig(
                          refCfg.copyWith(visible: false),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ColoredBox(
                    color: tokens.canvas,
                    child: Center(
                      child: Text(
                        'Sample Reference\n(Scale: ${_scale.toStringAsFixed(1)}x)',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: tokens.textMuted, fontSize: 11),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
