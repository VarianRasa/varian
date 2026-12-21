import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/binder_payload.dart';
import 'package:varian/domain/models/node.dart';
import '../../../state/document_nodes_provider.dart';
import 'binder_cover_painter.dart';
import 'binder_scrap_catalog.dart';
import 'binder_scrap_painter.dart';

const _uuid = Uuid();

const _kInkTitle = Color(0xFF1B1B1B);
const _kInkHint = Color(0xFF9F9F9F);
const _kInkModeActive = Color(0xFF4A4A4A);
const _kInkModeIdle = Color(0xFFB3B3B3);
const _kInkAction = Color(0xFF686868);
const _kThumbTrack = Color(0xFFC5C6C3);

const _kSerifFamily = 'Georgia';
const _kSerifFallback = ['Times New Roman', 'Noto Serif', 'serif'];

/// Interactive 3D plush-covered lay-flat journal/scrapbook card rendered
/// directly inside the canvas surface, matching the reference video's
/// silhouette, colors, serif chrome, curved page-flip physics, cascade
/// accordion close animation, orbit camera, and inline scrap tray.
class BinderNode extends ConsumerStatefulWidget {
  final CanvasNode node;
  final bool editable;
  final bool active;

  const BinderNode({
    super.key,
    required this.node,
    required this.editable,
    required this.active,
  });

  @override
  ConsumerState<BinderNode> createState() => _BinderNodeState();
}

class _BinderNodeState extends ConsumerState<BinderNode>
    with TickerProviderStateMixin {
  // Cover open angle (0.0 = closed, 1.0 = flat open 180 deg)
  late final AnimationController _coverAnim;
  // Single curved page flip progress (0.0 = flat, 1.0 = flipped)
  late final AnimationController _flipAnim;
  // Cascade multi-page accordion close progress (0.0 = open, 1.0 = fanned shut)
  late final AnimationController _cascadeAnim;
  // Camera smooth reset ("front") animation
  late final AnimationController _cameraAnim;
  // Acrylic heart charm pendulum sway
  late final AnimationController _charmAnim;

  BinderScrapCategory _trayCategory = BinderScrapCategory.ticketsReceipts;
  String? _selectedScrapId;
  String? _editingScrapId;
  bool _editingTitle = false;

  TextEditingController? _inlineController;
  FocusNode? _inlineFocus;
  final ScrollController _trayScroll = ScrollController();

  // Interactive page-turn drag state
  bool _flipForward = true;
  bool _isDraggingPage = false;
  bool _isDraggingCover = false;
  int? _coverDragPointer;
  double _coverDragStartX = 0.0;
  double _coverDragStartVal = 0.0;
  bool _isFlipping = false;
  bool _isCascadingClose = false;

  // 3D orbit & zoom camera state
  double _yaw = 0.0;
  double _pitch = 0.0;
  double _zoom = 1.0;
  Offset _pan = Offset.zero;
  double _startYaw = 0.0;
  double _startPitch = 0.0;
  double _startZoom = 1.0;
  Offset _startPan = Offset.zero;
  double _charmAngle = 0.0;

  // Scrap drag-over state (when dragging from bottom tray)
  BinderScrapTemplate? _draggingTemplate;
  Offset? _dragPointerLocal;
  String? _draggingPlacedScrapId;
  Offset _placedDragOrigin = Offset.zero;
  Offset _placedDragPointerOrigin = Offset.zero;
  BinderPageSide _placedDragSide = BinderPageSide.right;

  // Global key for converting pointer coordinates onto the book spread
  final GlobalKey _spreadKey = GlobalKey();

  BinderPayload get payload => widget.node.payload as BinderPayload;

  List<BinderPage> get spreads => payload.spreads;

  int get currentSpread => payload.currentSpread.clamp(-1, spreads.length - 1);

  bool get isClosed => currentSpread < 0;

  BinderMode get mode => payload.mode;

  @override
  void initState() {
    super.initState();
    _coverAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: isClosed ? 0.0 : 1.0,
    );
    _flipAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 580),
      value: 0.0,
    );
    _cascadeAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
      value: 0.0,
    );
    _cameraAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _charmAnim =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 900),
        )..addListener(() {
          final t = _charmAnim.value;
          setState(() {
            _charmAngle = math.sin(t * math.pi * 4) * (1 - t) * 0.22;
          });
        });
  }

  @override
  void didUpdateWidget(covariant BinderNode oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldP = oldWidget.node.payload as BinderPayload;
    final newP = payload;
    if (oldP.currentSpread != newP.currentSpread &&
        !_isDraggingCover &&
        !_isCascadingClose) {
      if (newP.isClosed && _coverAnim.value > 0.01) {
        _coverAnim.reverse();
      } else if (!newP.isClosed && _coverAnim.value < 0.99) {
        _coverAnim.forward();
      }
    }
  }

  @override
  void dispose() {
    _coverAnim.dispose();
    _flipAnim.dispose();
    _cascadeAnim.dispose();
    _cameraAnim.dispose();
    _charmAnim.dispose();
    _trayScroll.dispose();
    _inlineController?.dispose();
    _inlineFocus?.dispose();
    super.dispose();
  }

  void _commitPayload(BinderPayload next) {
    if (!widget.editable) return;
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(widget.node.copyWith(payload: next));
  }

  void _pulseCharm() {
    _charmAnim.forward(from: 0.0);
  }

  void _setMode(BinderMode next) {
    if (next == mode && !(next == BinderMode.stick && isClosed)) return;
    _commitInlineEdit();
    setState(() {
      if (next != BinderMode.stick) _selectedScrapId = null;
    });
    if (next == BinderMode.stick && isClosed) {
      _pulseCharm();
      _coverAnim.animateTo(1.0, curve: Curves.easeOutCubic);
      _commitPayload(payload.copyWith(currentSpread: 0, mode: next));
      return;
    }
    _commitPayload(payload.copyWith(mode: next));
  }

  void _addEditableNoteAt(BinderPageSide side, double x, double y) {
    if (!widget.editable || isClosed) return;
    final page = spreads[currentSpread];
    final maxZ = page.scraps.isEmpty
        ? 0
        : page.scraps.map((s) => s.zIndex).reduce(math.max) + 1;
    final note = BinderScrap(
      id: 'note-${_uuid.v4().substring(0, 8)}',
      kind: 'custom_note',
      category: BinderScrapCategory.labelsNotes,
      side: side,
      x: x.clamp(0.12, 0.88),
      y: y.clamp(0.12, 0.88),
      baseWidth: 108,
      baseHeight: 82,
      zIndex: maxZ,
      text: '',
      subtext: '',
      accentColor: 0xFFFFF8E8,
    );
    final nextSpreads = [...spreads];
    nextSpreads[currentSpread] = page.copyWith(scraps: [...page.scraps, note]);
    _commitPayload(
      payload.copyWith(spreads: nextSpreads, mode: BinderMode.stick),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startInlineScrapEdit(note);
    });
  }

  void _adjustZoom(double delta) {
    setState(() {
      _zoom = (_zoom + delta).clamp(0.55, 3.2);
    });
  }

  void _resetCameraFront() {
    _startYaw = _yaw;
    _startPitch = _pitch;
    _startZoom = _zoom;
    _startPan = _pan;
    _cameraAnim.removeListener(_onCameraAnimTick);
    _cameraAnim.addListener(_onCameraAnimTick);
    _cameraAnim.forward(from: 0.0);
  }

  void _onCameraAnimTick() {
    final t = Curves.easeOutCubic.transform(_cameraAnim.value);
    setState(() {
      _yaw = _startYaw * (1 - t);
      _pitch = _startPitch * (1 - t);
      _zoom = _startZoom + (1.0 - _startZoom) * t;
      _pan = Offset.lerp(_startPan, Offset.zero, t) ?? Offset.zero;
    });
  }

  Future<void> _openBook() async {
    if (!isClosed && _coverAnim.value >= 0.99) return;
    _pulseCharm();
    await _coverAnim.animateTo(1.0, curve: Curves.easeOutCubic);
    if (!mounted) return;
    _commitPayload(payload.copyWith(currentSpread: 0));
  }

  Future<void> _closeBookCascade() async {
    if (isClosed || _isCascadingClose) return;
    _commitInlineEdit();
    setState(() {
      _selectedScrapId = null;
      _isCascadingClose = true;
    });
    // Rapid staggered multi-page accordion fan-shut matching burst_close
    await _cascadeAnim.forward(from: 0.0);
    if (!mounted) return;
    _cascadeAnim.value = 0.0;
    // Immediately swing the thick plush front cover shut left-to-right
    await _coverAnim.animateTo(0.0, curve: Curves.easeInOutCubic);
    if (!mounted) return;
    setState(() => _isCascadingClose = false);
    _pulseCharm();
    _commitPayload(payload.copyWith(currentSpread: -1, mode: BinderMode.turn));
  }

  Future<void> _finishPageFlip({
    required bool forward,
    required double from,
  }) async {
    if (_isFlipping) return;
    if (forward && currentSpread >= spreads.length - 1) return;
    if (!forward && currentSpread <= 0) {
      await _closeBookCascade();
      return;
    }
    setState(() {
      _flipForward = forward;
      _isFlipping = true;
    });
    _flipAnim.value = from;
    await _flipAnim.animateTo(1.0, curve: Curves.easeOutCubic);
    if (!mounted) return;
    final nextSpread = forward ? currentSpread + 1 : currentSpread - 1;
    setState(() {
      _isFlipping = false;
      _flipAnim.value = 0.0;
      _selectedScrapId = null;
    });
    _commitPayload(payload.copyWith(currentSpread: nextSpread));
  }

  void _addBlankSpread() {
    final nextSpreads = [
      ...spreads,
      BinderPage(id: 'spread-${_uuid.v4().substring(0, 6)}'),
    ];
    _commitPayload(
      payload.copyWith(
        spreads: nextSpreads,
        currentSpread: nextSpreads.length - 1,
      ),
    );
  }

  BinderScrap? _findSelectedScrap() {
    final id = _selectedScrapId;
    if (id == null || isClosed) return null;
    final page = spreads[currentSpread];
    for (final s in page.scraps) {
      if (s.id == id) return s;
    }
    return null;
  }

  void _updateScrap(BinderScrap updated) {
    if (isClosed) return;
    final idx = currentSpread;
    final page = spreads[idx];
    final nextScraps = [
      for (final s in page.scraps)
        if (s.id == updated.id) updated else s,
    ];
    final nextSpreads = [...spreads];
    nextSpreads[idx] = page.copyWith(scraps: nextScraps);
    _commitPayload(payload.copyWith(spreads: nextSpreads));
  }

  void _deleteSelectedScrap() {
    final id = _selectedScrapId;
    if (id == null || isClosed) return;
    final idx = currentSpread;
    final page = spreads[idx];
    final nextSpreads = [...spreads];
    nextSpreads[idx] = page.copyWith(
      scraps: page.scraps.where((s) => s.id != id).toList(),
    );
    setState(() => _selectedScrapId = null);
    _commitPayload(payload.copyWith(spreads: nextSpreads));
  }

  void _shiftScrapZ(int delta) {
    final sel = _findSelectedScrap();
    if (sel == null || isClosed) return;
    final page = spreads[currentSpread];
    final sideList = page.scrapsOn(sel.side);
    final pos = sideList.indexWhere((s) => s.id == sel.id);
    if (pos < 0) return;
    final target = (pos + delta).clamp(0, sideList.length - 1);
    if (target == pos) return;
    sideList.removeAt(pos);
    sideList.insert(target, sel);
    final reindexed = {
      for (int i = 0; i < sideList.length; i++) sideList[i].id: i,
    };
    final nextScraps = [
      for (final s in page.scraps)
        reindexed.containsKey(s.id) ? s.copyWith(zIndex: reindexed[s.id]!) : s,
    ];
    final nextSpreads = [...spreads];
    nextSpreads[currentSpread] = page.copyWith(scraps: nextScraps);
    _commitPayload(payload.copyWith(spreads: nextSpreads));
  }

  void _dropScrapAt(BinderScrapTemplate template, Offset globalPos) {
    if (isClosed) return;
    final box = _spreadKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(globalPos);
    final spreadW = box.size.width;
    final spreadH = box.size.height;
    final halfW = spreadW * 0.5;
    final side = local.dx < halfW ? BinderPageSide.left : BinderPageSide.right;
    final pageX = side == BinderPageSide.left
        ? (local.dx / halfW)
        : ((local.dx - halfW) / halfW);
    final pageY = local.dy / spreadH;

    final page = spreads[currentSpread];
    final maxZ = page.scraps.isEmpty
        ? 0
        : page.scraps.map((s) => s.zIndex).reduce(math.max) + 1;
    final newScrap = template.instantiate(
      id: 'sc-${_uuid.v4().substring(0, 8)}',
      side: side,
      x: pageX.clamp(-0.28, 1.28),
      y: pageY.clamp(-0.25, 1.25),
      zIndex: maxZ,
    );
    final nextSpreads = [...spreads];
    nextSpreads[currentSpread] = page.copyWith(
      scraps: [...page.scraps, newScrap],
    );
    setState(() {
      _selectedScrapId = newScrap.id;
    });
    _commitPayload(payload.copyWith(spreads: nextSpreads));
  }

  void _startInlineTitleEdit() {
    if (!widget.editable) return;
    _commitInlineEdit();
    _inlineController = TextEditingController(text: payload.title);
    _inlineFocus = FocusNode();
    setState(() {
      _editingTitle = true;
      _editingScrapId = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _inlineFocus?.requestFocus();
    });
  }

  void _startInlineScrapEdit(BinderScrap scrap) {
    if (!widget.editable) return;
    _commitInlineEdit();
    _inlineController = TextEditingController(text: scrap.text);
    _inlineFocus = FocusNode();
    setState(() {
      _selectedScrapId = scrap.id;
      _editingScrapId = scrap.id;
      _editingTitle = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _inlineFocus?.requestFocus();
    });
  }

  void _commitInlineEdit() {
    if (_editingTitle && _inlineController != null) {
      final text = _inlineController!.text.trim();
      _commitPayload(
        payload.copyWith(title: text.isEmpty ? 'my journal book' : text),
      );
    } else if (_editingScrapId != null && _inlineController != null) {
      final id = _editingScrapId!;
      if (!isClosed) {
        final page = spreads[currentSpread];
        for (final s in page.scraps) {
          if (s.id == id) {
            _updateScrap(s.copyWith(text: _inlineController!.text));
            break;
          }
        }
      }
    }
    _inlineController?.dispose();
    _inlineFocus?.dispose();
    _inlineController = null;
    _inlineFocus = null;
    if (mounted && (_editingTitle || _editingScrapId != null)) {
      setState(() {
        _editingTitle = false;
        _editingScrapId = null;
      });
    }
  }

  Future<void> _pickCustomPhoto() async {
    if (!widget.editable || isClosed) return;
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    if (bytes.isEmpty) return;
    final dataUrl = 'data:image/png;base64,${base64Encode(bytes)}';
    final page = spreads[currentSpread];
    final maxZ = page.scraps.isEmpty
        ? 0
        : page.scraps.map((s) => s.zIndex).reduce(math.max) + 1;
    final newScrap = BinderScrap(
      id: 'photo-${_uuid.v4().substring(0, 8)}',
      kind: 'polaroid_portrait',
      category: BinderScrapCategory.photos,
      side: BinderPageSide.right,
      x: 0.5,
      y: 0.45,
      baseWidth: 112,
      baseHeight: 132,
      zIndex: maxZ,
      text: files.first.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
      imageDataUrl: dataUrl,
    );
    final nextSpreads = [...spreads];
    nextSpreads[currentSpread] = page.copyWith(
      scraps: [...page.scraps, newScrap],
    );
    setState(() => _selectedScrapId = newScrap.id);
    _commitPayload(payload.copyWith(spreads: nextSpreads));
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = isClosed
        ? 'drag the cover to open'
        : switch (mode) {
            BinderMode.stick =>
              'drag a scrap onto the page, drag empty space to move the view',
            BinderMode.orbit => 'drag to look around, scroll or pinch to zoom',
            BinderMode.turn => '',
          };

    final selectedScrap = _findSelectedScrap();

    return Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.delete ||
                event.logicalKey == LogicalKeyboardKey.backspace) &&
            _selectedScrapId != null &&
            _editingScrapId == null &&
            !_editingTitle) {
          _deleteSelectedScrap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Listener(
        onPointerSignal: (signal) {
          if (signal is PointerScrollEvent && widget.active) {
            _adjustZoom(-signal.scrollDelta.dy * 0.0018);
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            final trayHeight = (!isClosed && mode == BinderMode.stick)
                ? 96.0
                : 0.0;

            return Stack(
              clipBehavior: Clip.none,
              children: [
                // Pure interactive 3D journal stage (full bleed so overlays float on top)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onPanStart: (details) {
                      if (!widget.active) return;
                      if (mode == BinderMode.orbit ||
                          (mode == BinderMode.stick &&
                              _draggingPlacedScrapId == null &&
                              _draggingTemplate == null)) {
                        _startYaw = _yaw;
                        _startPitch = _pitch;
                        _startPan = details.localPosition;
                      }
                    },
                    onPanUpdate: (details) {
                      if (!widget.active) return;
                      if (mode == BinderMode.orbit ||
                          (mode == BinderMode.stick &&
                              _draggingPlacedScrapId == null &&
                              _draggingTemplate == null)) {
                        final delta = details.localPosition - _startPan;
                        setState(() {
                          _yaw = (_startYaw + delta.dx * 0.0075).clamp(
                            -1.35,
                            1.35,
                          );
                          _pitch = (_startPitch - delta.dy * 0.0075).clamp(
                            -1.25,
                            1.25,
                          );
                        });
                      }
                    },
                    onTap: () {
                      if (_selectedScrapId != null ||
                          _editingScrapId != null ||
                          _editingTitle) {
                        _commitInlineEdit();
                        setState(() => _selectedScrapId = null);
                      }
                    },
                    child: Center(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([
                          _coverAnim,
                          _flipAnim,
                          _cascadeAnim,
                        ]),
                        builder: (context, _) {
                          return _build3DStage(w, h, trayHeight);
                        },
                      ),
                    ),
                  ),
                ),

                // Top minimal floating classic serif chrome (exact video layout)
                Positioned(
                  top: 12,
                  left: 16,
                  right: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildEditableTitle(),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: _kSerifFamily,
                            fontFamilyFallback: _kSerifFallback,
                            fontSize: 11.5,
                            color: _kInkHint,
                            height: 1.2,
                          ),
                        ),
                      ],
                      if (!isClosed &&
                          mode == BinderMode.stick &&
                          selectedScrap != null) ...[
                        const SizedBox(height: 8),
                        _buildScrapActionToolbar(selectedScrap),
                      ],
                    ],
                  ),
                ),

                // Drag preview ghost while dragging scrap out of bottom tray
                if (_draggingTemplate != null && _dragPointerLocal != null)
                  Positioned(
                    left:
                        _dragPointerLocal!.dx - _draggingTemplate!.width * 0.4,
                    top:
                        _dragPointerLocal!.dy - _draggingTemplate!.height * 0.4,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: 0.88,
                        child: SizedBox(
                          width: _draggingTemplate!.width * 0.8,
                          height: _draggingTemplate!.height * 0.8,
                          child: CustomPaint(
                            painter: BinderScrapPainter(
                              scrap: _draggingTemplate!.instantiate(
                                id: 'ghost',
                                side: BinderPageSide.right,
                                x: 0.5,
                                y: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Bottom floating scrap tray (stick mode) + always-visible serif bar
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 8,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isClosed && mode == BinderMode.stick)
                        _buildScrapTray(w),
                      const SizedBox(height: 6),
                      _buildBottomModeBar(),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildEditableTitle() {
    if (_editingTitle && _inlineController != null) {
      return SizedBox(
        width: 220,
        child: TextField(
          controller: _inlineController,
          focusNode: _inlineFocus,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: _kSerifFamily,
            fontFamilyFallback: _kSerifFallback,
            fontSize: 19,
            color: _kInkTitle,
          ),
          decoration: const InputDecoration(
            isDense: true,
            filled: false,
            fillColor: Colors.transparent,
            hoverColor: Colors.transparent,
            contentPadding: EdgeInsets.symmetric(vertical: 2),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
          ),
          onSubmitted: (_) => _commitInlineEdit(),
          onTapOutside: (_) => _commitInlineEdit(),
        ),
      );
    }
    return GestureDetector(
      onDoubleTap: _startInlineTitleEdit,
      child: Text(
        payload.title,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: _kSerifFamily,
          fontFamilyFallback: _kSerifFallback,
          fontSize: 19,
          fontWeight: FontWeight.w400,
          color: _kInkTitle,
          height: 1.15,
        ),
      ),
    );
  }

  Widget _buildScrapActionToolbar(BinderScrap scrap) {
    Widget btn(String label, VoidCallback onTap) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: _kSerifFamily,
            fontFamilyFallback: _kSerifFallback,
            fontSize: 12.5,
            color: _kInkTitle,
          ),
        ),
      ),
    );

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        btn('↺ rotate', () {
          _updateScrap(scrap.copyWith(rotation: scrap.rotation - 0.14));
        }),
        btn('rotate ↻', () {
          _updateScrap(scrap.copyWith(rotation: scrap.rotation + 0.14));
        }),
        btn('smaller', () {
          _updateScrap(
            scrap.copyWith(scale: (scrap.scale - 0.14).clamp(0.45, 2.4)),
          );
        }),
        btn('larger', () {
          _updateScrap(
            scrap.copyWith(scale: (scrap.scale + 0.14).clamp(0.45, 2.4)),
          );
        }),
        btn('forward', () => _shiftScrapZ(1)),
        btn('backward', () => _shiftScrapZ(-1)),
        btn('edit', () => _startInlineScrapEdit(scrap)),
        btn('remove', _deleteSelectedScrap),
      ],
    );
  }

  Widget _buildBottomModeBar() {
    Widget modeBtn(String label, BinderMode m) {
      final active = mode == m;
      return InkWell(
        onTap: () => _setMode(m),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Container(
            padding: const EdgeInsets.only(bottom: 1),
            decoration: active
                ? const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: _kInkModeActive, width: 1.0),
                    ),
                  )
                : null,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: _kSerifFamily,
                fontFamilyFallback: _kSerifFallback,
                fontSize: 13.5,
                color: active ? _kInkModeActive : _kInkModeIdle,
              ),
            ),
          ),
        ),
      );
    }

    Widget actionBtn(String label, VoidCallback onTap) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: _kSerifFamily,
            fontFamilyFallback: _kSerifFallback,
            fontSize: 13.5,
            color: _kInkAction,
          ),
        ),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        modeBtn('turn', BinderMode.turn),
        modeBtn('stick', BinderMode.stick),
        modeBtn('orbit', BinderMode.orbit),
        const SizedBox(width: 14),
        actionBtn('−', () => _adjustZoom(-0.2)),
        actionBtn('+', () => _adjustZoom(0.2)),
        const SizedBox(width: 14),
        actionBtn('front', _resetCameraFront),
        actionBtn('close', _closeBookCascade),
      ],
    );
  }

  Widget _buildScrapTray(double maxWidth) {
    final templates = BinderScrapCatalog.forCategory(_trayCategory);
    return SizedBox(
      width: math.min(maxWidth - 28, 560),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: exact 9 lowercase serif category tabs + pinned +note / +page
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final cat in BinderScrapCategory.values)
                        InkWell(
                          onTap: () => setState(() => _trayCategory = cat),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 3,
                            ),
                            child: Container(
                              padding: const EdgeInsets.only(bottom: 1),
                              decoration: cat == _trayCategory
                                  ? const BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: _kInkModeActive,
                                          width: 1.0,
                                        ),
                                      ),
                                    )
                                  : null,
                              child: Text(
                                cat.label,
                                style: TextStyle(
                                  fontFamily: _kSerifFamily,
                                  fontFamilyFallback: _kSerifFallback,
                                  fontSize: 11.2,
                                  color: cat == _trayCategory
                                      ? _kInkModeActive
                                      : _kInkModeIdle,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 12,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                color: const Color(0xFFD5D4D1),
              ),
              InkWell(
                onTap: () => _addEditableNoteAt(BinderPageSide.right, 0.5, 0.5),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  child: Text(
                    '+ note',
                    style: TextStyle(
                      fontFamily: _kSerifFamily,
                      fontFamilyFallback: _kSerifFallback,
                      fontSize: 11.2,
                      color: _kInkAction,
                    ),
                  ),
                ),
              ),
              InkWell(
                onTap: _addBlankSpread,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  child: Text(
                    '+ page',
                    style: TextStyle(
                      fontFamily: _kSerifFamily,
                      fontFamilyFallback: _kSerifFallback,
                      fontSize: 11.2,
                      color: _kInkAction,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          // Row 2: horizontal scrollable scrap thumbnails w/ thin #c5c6c3 bar
          SizedBox(
            height: 54,
            child: RawScrollbar(
              controller: _trayScroll,
              thumbVisibility: true,
              thumbColor: _kThumbTrack,
              thickness: 3.0,
              radius: const Radius.circular(2),
              child: ListView.separated(
                controller: _trayScroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 7, left: 4, right: 4),
                itemCount:
                    templates.length +
                    (_trayCategory == BinderScrapCategory.photos ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  if (_trayCategory == BinderScrapCategory.photos &&
                      index == 0) {
                    return InkWell(
                      onTap: _pickCustomPhoto,
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F3F1),
                          border: Border.all(
                            color: const Color(0xFFC5C6C3),
                            width: 1.0,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Text(
                          'photo',
                          style: TextStyle(
                            fontFamily: _kSerifFamily,
                            fontSize: 9.5,
                            color: _kInkAction,
                          ),
                        ),
                      ),
                    );
                  }
                  final t =
                      templates[_trayCategory == BinderScrapCategory.photos
                          ? index - 1
                          : index];
                  final aspect = (t.width / t.height).clamp(0.45, 2.2);
                  final previewH = 42.0;
                  final previewW = (previewH * aspect).clamp(24.0, 62.0);
                  final sample = t.instantiate(
                    id: 'tray-${t.kind}',
                    side: BinderPageSide.right,
                    x: 0.5,
                    y: 0.5,
                  );

                  return MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: GestureDetector(
                      onPanStart: (details) {
                        final box = context.findRenderObject() as RenderBox?;
                        final cardBox =
                            this.context.findRenderObject() as RenderBox?;
                        if (box == null || cardBox == null) return;
                        setState(() {
                          _draggingTemplate = t;
                          _dragPointerLocal = cardBox.globalToLocal(
                            details.globalPosition,
                          );
                        });
                      },
                      onPanUpdate: (details) {
                        final cardBox =
                            this.context.findRenderObject() as RenderBox?;
                        if (cardBox == null) return;
                        setState(() {
                          _dragPointerLocal = cardBox.globalToLocal(
                            details.globalPosition,
                          );
                        });
                      },
                      onPanEnd: (details) {
                        final tpl = _draggingTemplate;
                        if (tpl != null) {
                          _dropScrapAt(tpl, details.globalPosition);
                        }
                        setState(() {
                          _draggingTemplate = null;
                          _dragPointerLocal = null;
                        });
                      },
                      onTap: () {
                        // Quick-tap places scrap at center of current right page
                        final box =
                            _spreadKey.currentContext?.findRenderObject()
                                as RenderBox?;
                        if (box != null) {
                          _dropScrapAt(
                            t,
                            box.localToGlobal(
                              Offset(
                                box.size.width * 0.72,
                                box.size.height * 0.5,
                              ),
                            ),
                          );
                        }
                      },
                      child: SizedBox(
                        width: previewW,
                        height: previewH,
                        child: CustomPaint(
                          painter: BinderScrapPainter(scrap: sample),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _build3DStage(double viewportW, double viewportH, double trayHeight) {
    final availH = math.max(180.0, viewportH - trayHeight - 108);
    final availW = math.max(240.0, viewportW - 96);

    // Classic B6/A5 plush journal proportion from f_050 (~0.774)
    final maxPageH = math.min(availH * 0.88, availW * 0.5 * 1.24);
    final pageH = maxPageH.clamp(160.0, 320.0);
    final pageW = pageH * 0.74;
    final coverOverhang = 10.0;

    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.00145)
      ..translateByDouble(_pan.dx, _pan.dy, 0.0, 1.0)
      ..scaleByDouble(_zoom, _zoom, 1.0, 1.0)
      ..rotateX(_pitch)
      ..rotateY(_yaw);

    // Offset closed book horizontally so its center rests nicely mid-frame
    final coverT = _coverAnim.value;
    final centerShiftX = -pageW * 0.5 * (1.0 - coverT);

    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: Transform.translate(
        offset: Offset(centerShiftX, 8),
        child: SizedBox(
          width: pageW * 2 + coverOverhang * 2,
          height: pageH + coverOverhang * 2,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Edge-on stacked sandwich thickness visible during 3D orbit (f_051)
              if (_pitch.abs() > 0.25 || _yaw.abs() > 0.25)
                Positioned.fill(
                  child: _buildOrbitPageStack(pageW, pageH, coverOverhang),
                ),

              // Open spread (always rendered beneath the swinging cover)
              if (coverT > 0.02 || !isClosed)
                _buildOpenSpread(pageW, pageH, coverOverhang),

              // Cascade accordion fan-shut leaves when closing (burst_close)
              if (_isCascadingClose)
                _buildCascadeLeaves(pageW, pageH, coverOverhang),

              // Closed-book protruding ephemera silhouette peeking past edges (f_050)
              if (coverT < 0.92)
                _buildClosedProtrudingEphemera(
                  pageW,
                  pageH,
                  coverOverhang,
                  1.0 - coverT,
                ),

              // Hinged thick fuzzy pink plush front cover (left spine edge hinge!)
              if (coverT < 0.999)
                _buildHingedFrontCover(pageW, pageH, coverOverhang, coverT),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrbitPageStack(double pageW, double pageH, double overhang) {
    final stackOffset = Offset(_yaw * -6.0, _pitch * 9.0);
    return Transform.translate(
      offset: stackOffset,
      child: Center(
        child: Container(
          width: (isClosed ? pageW : pageW * 2) + overhang * 1.4,
          height: pageH + overhang * 1.4,
          decoration: BoxDecoration(
            color: const Color(0xFFC98AB8),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE6E4E2), width: 2.0),
          ),
        ),
      ),
    );
  }

  Widget _buildClosedProtrudingEphemera(
    double pageW,
    double pageH,
    double overhang,
    double opacity,
  ) {
    // Signature messy layered scraps peeking from closed plush cover (f_050)
    return Positioned(
      left: pageW + overhang,
      top: overhang,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: IgnorePointer(
          child: SizedBox(
            width: pageW,
            height: pageH,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  right: -34,
                  top: 32,
                  child: SizedBox(
                    width: 60,
                    height: 18,
                    child: CustomPaint(
                      painter: BinderScrapPainter(
                        scrap: const BinderScrap(
                          id: 'peek-green',
                          kind: 'green_gingham_tape',
                          category: BinderScrapCategory.tapes,
                          accentColor: 0xFF82C350,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -22,
                  top: 86,
                  child: Transform.rotate(
                    angle: 0.04,
                    child: SizedBox(
                      width: 56,
                      height: 82,
                      child: CustomPaint(
                        painter: BinderScrapPainter(
                          scrap: const BinderScrap(
                            id: 'peek-tag',
                            kind: 'hanging_tag',
                            category: BinderScrapCategory.ticketsReceipts,
                            text: 'same',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -18,
                  bottom: 18,
                  child: Transform.rotate(
                    angle: 0.08,
                    child: SizedBox(
                      width: 48,
                      height: 62,
                      child: CustomPaint(
                        painter: BinderScrapPainter(
                          scrap: const BinderScrap(
                            id: 'peek-gingham',
                            kind: 'gingham_swatch',
                            category: BinderScrapCategory.fabric,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: -18,
                  child: Transform.rotate(
                    angle: -0.05,
                    child: SizedBox(
                      width: 72,
                      height: 44,
                      child: CustomPaint(
                        painter: BinderScrapPainter(
                          scrap: const BinderScrap(
                            id: 'peek-top',
                            kind: 'polaroid_portrait',
                            category: BinderScrapCategory.photos,
                            accentColor: 0xFFE8B4A0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 34,
                  bottom: -14,
                  child: SizedBox(
                    width: 72,
                    height: 22,
                    child: CustomPaint(
                      painter: BinderScrapPainter(
                        scrap: const BinderScrap(
                          id: 'peek-bottom',
                          kind: 'coral_torn_tape',
                          category: BinderScrapCategory.tapes,
                          accentColor: 0xFFCF342C,
                        ),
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

  Widget _buildHingedFrontCover(
    double pageW,
    double pageH,
    double overhang,
    double coverT,
  ) {
    final coverW = pageW + overhang;
    final coverH = pageH + overhang * 2;
    // Rotate left-spine hinged cover from 0 rad (closed) to -pi rad (flat open on left)
    final angle = -coverT * math.pi;
    final showingInside = angle.abs() > math.pi / 2;

    return Positioned(
      left: pageW + overhang,
      top: 0,
      width: coverW,
      height: coverH,
      child: MouseRegion(
        cursor: _isDraggingCover
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (!widget.active) return;
            // Require primary (left) mouse button hold-and-drag to open cover
            if (event.buttons != kPrimaryMouseButton) return;
            _coverDragPointer = event.pointer;
            _coverDragStartX = event.position.dx;
            _coverDragStartVal = _coverAnim.value;
            setState(() => _isDraggingCover = true);
          },
          onPointerMove: (event) {
            if (_coverDragPointer != event.pointer || !_isDraggingCover) return;
            final dx = event.position.dx - _coverDragStartX;
            final next = (_coverDragStartVal - dx / (pageW * 1.15)).clamp(
              0.0,
              1.0,
            );
            _coverAnim.value = next;
          },
          onPointerUp: (event) {
            if (_coverDragPointer != event.pointer) return;
            _coverDragPointer = null;
            setState(() => _isDraggingCover = false);
            // Open only after genuine horizontal drag past threshold
            if (_coverAnim.value >= 0.36) {
              _openBook();
            } else {
              _pulseCharm();
              _coverAnim.animateTo(0.0, curve: Curves.easeOutBack);
            }
          },
          onPointerCancel: (event) {
            if (_coverDragPointer != event.pointer) return;
            _coverDragPointer = null;
            setState(() => _isDraggingCover = false);
            _coverAnim.animateTo(0.0, curve: Curves.easeOutBack);
          },
          child: Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0018)
              ..rotateY(angle),
            child: showingInside
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: CustomPaint(
                      painter: BinderPlushLiningPainter(
                        liningColor: payload.liningColor,
                      ),
                    ),
                  )
                : CustomPaint(
                    painter: BinderPlushCoverPainter(
                      coverColor: payload.coverColor,
                      charmColor: payload.charmColor,
                      charmAngle: _charmAngle,
                      lightShift: _yaw,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildCascadeLeaves(double pageW, double pageH, double overhang) {
    final t = Curves.easeInOutCubic.transform(_cascadeAnim.value);
    const leafCount = 6;
    return Positioned(
      left: overhang,
      top: overhang,
      width: pageW * 2,
      height: pageH,
      child: Stack(
        children: [
          for (int i = 0; i < leafCount; i++)
            Builder(
              builder: (context) {
                final delay = i * 0.085;
                final lt = ((t - delay) / (1.0 - delay * 0.65)).clamp(0.0, 1.0);
                final angle = -math.pi * (1.0 - lt);
                return Positioned(
                  left: pageW,
                  top: 0,
                  width: pageW,
                  height: pageH,
                  child: Transform(
                    alignment: Alignment.centerLeft,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0018)
                      ..rotateY(angle),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Color.lerp(
                          const Color(0xFFF1F1F0),
                          const Color(0xFF9EA2A8),
                          math.sin(lt * math.pi) * 0.45,
                        ),
                        border: Border.all(
                          color: const Color(0xFFD0CFCB),
                          width: 0.7,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildOpenSpread(double pageW, double pageH, double overhang) {
    final maxIdx = spreads.isEmpty ? 0 : spreads.length - 1;
    final spreadIdx = currentSpread < 0
        ? 0
        : (currentSpread > maxIdx ? maxIdx : currentSpread);
    final spread = spreads.isNotEmpty
        ? spreads[spreadIdx]
        : const BinderPage(id: 'empty');

    // Underlying target spread peeking under the curved flipping leaf
    final rawTarget = _flipForward ? spreadIdx + 1 : spreadIdx - 1;
    final targetIdx = _isFlipping
        ? (rawTarget < 0 ? 0 : (rawTarget > maxIdx ? maxIdx : rawTarget))
        : spreadIdx;
    final targetSpread = spreads.isNotEmpty
        ? spreads[targetIdx]
        : const BinderPage(id: 'empty');

    final leftPage = (_isFlipping && !_flipForward) ? targetSpread : spread;
    final rightPage = (_isFlipping && _flipForward) ? targetSpread : spread;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Pink plush cover board backing rim peeking past open pages (f_040)
        Positioned.fill(
          child: CustomPaint(
            painter: BinderPlushLiningPainter(liningColor: payload.liningColor),
          ),
        ),

        // Open blank two-page spread
        Positioned(
          key: _spreadKey,
          left: overhang,
          top: overhang,
          width: pageW * 2,
          height: pageH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Left stationary page + drag-to-turn-backward
              Positioned(
                left: 0,
                top: 0,
                width: pageW,
                height: pageH,
                child: _buildPageFace(
                  page: leftPage,
                  side: BinderPageSide.left,
                  width: pageW,
                  height: pageH,
                  isFlippingTarget: _isFlipping && !_flipForward,
                ),
              ),
              // Right stationary page + drag-to-turn-forward
              Positioned(
                left: pageW,
                top: 0,
                width: pageW,
                height: pageH,
                child: _buildPageFace(
                  page: rightPage,
                  side: BinderPageSide.right,
                  width: pageW,
                  height: pageH,
                  isFlippingTarget: _isFlipping && _flipForward,
                ),
              ),

              // Mirrored translucent reverse overhang of the previous spread's right page
              if (spreadIdx > 0 && !_isFlipping)
                _buildReverseOverhangHint(spreads[spreadIdx - 1], pageW, pageH),

              // Curved deformable 3D turning leaf with cast shadow & cool shading!
              if (_isFlipping || _isDraggingPage)
                _buildCurvedTurningLeaf(
                  frontPage: _flipForward ? spread : targetSpread,
                  backPage: _flipForward ? targetSpread : spread,
                  pageW: pageW,
                  pageH: pageH,
                  t: _flipAnim.value,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReverseOverhangHint(
    BinderPage prevSpread,
    double pageW,
    double pageH,
  ) {
    final overhanging = prevSpread
        .scrapsOn(BinderPageSide.right)
        .where((s) => s.x > 0.72 || s.y < 0.08 || s.y > 0.92)
        .toList();
    if (overhanging.isEmpty) return const SizedBox.shrink();

    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final s in overhanging)
            Positioned(
              left: (1.0 - s.x) * pageW - s.baseWidth * s.scale * 0.5,
              top: s.y * pageH - s.baseHeight * s.scale * 0.5,
              width: s.baseWidth * s.scale,
              height: s.baseHeight * s.scale,
              child: Transform.rotate(
                angle: -s.rotation,
                child: Opacity(
                  opacity: 0.34,
                  child: CustomPaint(
                    painter: BinderScrapPainter(scrap: s, isReverseSide: true),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCurvedTurningLeaf({
    required BinderPage frontPage,
    required BinderPage backPage,
    required double pageW,
    required double pageH,
    required double t,
  }) {
    final progress = _flipForward ? t : (1.0 - t);
    final angle = -progress * math.pi;
    final sinP = math.sin(progress * math.pi);
    final showBack = progress > 0.5;
    // Dynamic cool gray shadow & curving arch deformation matching f_038/f_056
    final coolGrayOverlay = Color.lerp(
      Colors.transparent,
      const Color(0xFF7E838A),
      sinP * 0.52,
    )!;
    final castShadowWidth = pageW * (0.28 + sinP * 0.42);

    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Moving cast shadow onto opposite stationary page (#636e70 from f_056)
          Positioned(
            left: progress < 0.5
                ? pageW - castShadowWidth * 0.35
                : pageW - castShadowWidth,
            top: 0,
            width: castShadowWidth,
            height: pageH,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: progress < 0.5
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  end: progress < 0.5
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  colors: [
                    const Color(0xFF636E70).withValues(alpha: sinP * 0.52),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // Curved bending leaf hinged along the spine crease
          Positioned(
            left: pageW,
            top: 0,
            width: pageW,
            height: pageH,
            child: Transform(
              alignment: Alignment.centerLeft,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0019)
                ..rotateY(angle)
                ..rotateZ(sinP * 0.035),
              child: showBack
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()..rotateY(math.pi),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          CustomPaint(
                            size: Size(pageW, pageH),
                            painter: BinderPaperGrainPainter(
                              paperColor: backPage.paperColor,
                              isLeftPage: true,
                              gutterShadowIntensity: 0.9,
                            ),
                          ),
                          for (final s in backPage.scrapsOn(
                            BinderPageSide.left,
                          ))
                            _buildStaticScrap(s, pageW, pageH),
                          Positioned.fill(
                            child: ColoredBox(color: coolGrayOverlay),
                          ),
                        ],
                      ),
                    )
                  : Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CustomPaint(
                          size: Size(pageW, pageH),
                          painter: BinderPaperGrainPainter(
                            paperColor: frontPage.paperColor,
                            isLeftPage: false,
                            gutterShadowIntensity: 0.9,
                          ),
                        ),
                        for (final s in frontPage.scrapsOn(
                          BinderPageSide.right,
                        ))
                          _buildStaticScrap(s, pageW, pageH),
                        Positioned.fill(
                          child: ColoredBox(color: coolGrayOverlay),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStaticScrap(BinderScrap s, double pageW, double pageH) {
    final sw = s.baseWidth * s.scale;
    final sh = s.baseHeight * s.scale;
    return Positioned(
      left: s.x * pageW - sw * 0.5,
      top: s.y * pageH - sh * 0.5,
      width: sw,
      height: sh,
      child: Transform.rotate(
        angle: s.rotation,
        child: CustomPaint(painter: BinderScrapPainter(scrap: s)),
      ),
    );
  }

  Widget _buildPageFace({
    required BinderPage page,
    required BinderPageSide side,
    required double width,
    required double height,
    required bool isFlippingTarget,
  }) {
    final pageScraps = page.scrapsOn(side);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (mode == BinderMode.turn && widget.active)
          ? (_) {
              final canGo = side == BinderPageSide.right
                  ? currentSpread < spreads.length - 1
                  : currentSpread >= 0;
              if (!canGo) return;
              setState(() {
                _isDraggingPage = true;
                _isFlipping = true;
                _flipForward = side == BinderPageSide.right;
                _flipAnim.value = 0.0;
              });
            }
          : null,
      onHorizontalDragUpdate: (mode == BinderMode.turn && widget.active)
          ? (details) {
              if (!_isDraggingPage) return;
              final delta = _flipForward
                  ? -details.delta.dx / (width * 1.15)
                  : details.delta.dx / (width * 1.15);
              _flipAnim.value = (_flipAnim.value + delta).clamp(0.0, 1.0);
            }
          : null,
      onHorizontalDragEnd: (mode == BinderMode.turn && widget.active)
          ? (_) {
              if (!_isDraggingPage) return;
              final v = _flipAnim.value;
              setState(() => _isDraggingPage = false);
              if (v > 0.24) {
                _finishPageFlip(forward: _flipForward, from: v);
              } else {
                _flipAnim.animateTo(0.0, curve: Curves.easeOutCubic).then((_) {
                  if (mounted) setState(() => _isFlipping = false);
                });
              }
            }
          : null,
      onTap: () {
        if (!widget.active) return;
        if (mode == BinderMode.turn) {
          if (side == BinderPageSide.right &&
              currentSpread < spreads.length - 1) {
            _finishPageFlip(forward: true, from: 0.0);
          } else if (side == BinderPageSide.left) {
            _finishPageFlip(forward: false, from: 0.0);
          }
        } else if (mode == BinderMode.stick && _selectedScrapId != null) {
          _commitInlineEdit();
          setState(() => _selectedScrapId = null);
        }
      },
      onDoubleTapDown:
          (mode == BinderMode.stick && widget.active && widget.editable)
          ? (details) {
              _addEditableNoteAt(
                side,
                details.localPosition.dx / width,
                details.localPosition.dy / height,
              );
            }
          : null,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: BinderPaperGrainPainter(
                paperColor: page.paperColor,
                isLeftPage: side == BinderPageSide.left,
              ),
            ),
          ),
          if (pageScraps.isEmpty && mode == BinderMode.stick)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  side == BinderPageSide.left
                      ? 'double-click to write'
                      : 'drag a scrap below',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: _kSerifFamily,
                    fontFamilyFallback: _kSerifFallback,
                    fontSize: 10.5,
                    fontStyle: FontStyle.italic,
                    color: Color(0xFFA9A6A2),
                  ),
                ),
              ),
            ),
          for (final scrap in pageScraps)
            _buildInteractiveScrap(scrap, width, height, side),
        ],
      ),
    );
  }

  Widget _buildInteractiveScrap(
    BinderScrap scrap,
    double pageW,
    double pageH,
    BinderPageSide side,
  ) {
    final sw = scrap.baseWidth * scrap.scale;
    final sh = scrap.baseHeight * scrap.scale;
    final isSelected = _selectedScrapId == scrap.id && mode == BinderMode.stick;
    final isEditing = _editingScrapId == scrap.id;

    Widget visual;
    if (scrap.imageDataUrl != null &&
        scrap.imageDataUrl!.startsWith('data:image/')) {
      final bytes = base64Decode(scrap.imageDataUrl!.split(',').last);
      visual = Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: BinderScrapPainter(scrap: scrap, selected: isSelected),
          ),
          Positioned(
            left: sw * 0.08,
            top: sh * 0.065,
            width: sw * 0.84,
            height: sh * 0.68,
            child: Image.memory(bytes, fit: BoxFit.cover),
          ),
        ],
      );
    } else {
      visual = CustomPaint(
        painter: BinderScrapPainter(scrap: scrap, selected: isSelected),
      );
    }

    return Positioned(
      left: scrap.x * pageW - sw * 0.5,
      top: scrap.y * pageH - sh * 0.5,
      width: sw,
      height: sh,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!widget.active) return;
          if (mode != BinderMode.stick) {
            _setMode(BinderMode.stick);
          }
          setState(() => _selectedScrapId = scrap.id);
        },
        onDoubleTap: () {
          if (!widget.active || !widget.editable) return;
          if (mode != BinderMode.stick) _setMode(BinderMode.stick);
          _startInlineScrapEdit(scrap);
        },
        onPanStart:
            (mode == BinderMode.stick && widget.active && widget.editable)
            ? (details) {
                setState(() {
                  _selectedScrapId = scrap.id;
                  _draggingPlacedScrapId = scrap.id;
                  _placedDragSide = side;
                  _placedDragOrigin = Offset(scrap.x, scrap.y);
                  _placedDragPointerOrigin = details.globalPosition;
                });
              }
            : null,
        onPanUpdate:
            (mode == BinderMode.stick && widget.active && widget.editable)
            ? (details) {
                if (_draggingPlacedScrapId != scrap.id) return;
                final delta = details.globalPosition - _placedDragPointerOrigin;
                final dx = delta.dx / (pageW * _zoom);
                final dy = delta.dy / (pageH * _zoom);
                double nextX = _placedDragOrigin.dx + dx;
                final nextY = (_placedDragOrigin.dy + dy).clamp(-0.30, 1.30);
                BinderPageSide nextSide = _placedDragSide;
                // Allow dragging scraps cleanly across the center spine gutter
                if (nextSide == BinderPageSide.left && nextX > 1.08) {
                  nextSide = BinderPageSide.right;
                  nextX -= 1.0;
                } else if (nextSide == BinderPageSide.right && nextX < -0.08) {
                  nextSide = BinderPageSide.left;
                  nextX += 1.0;
                }
                _updateScrap(
                  scrap.copyWith(
                    x: nextX.clamp(-0.35, 1.35),
                    y: nextY,
                    side: nextSide,
                  ),
                );
              }
            : null,
        onPanEnd: (mode == BinderMode.stick && widget.active && widget.editable)
            ? (_) {
                if (_draggingPlacedScrapId == scrap.id) {
                  setState(() => _draggingPlacedScrapId = null);
                }
              }
            : null,
        child: Transform.rotate(
          angle: scrap.rotation,
          child: isEditing && _inlineController != null
              ? Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    border: Border.all(
                      color: const Color(0xFF4F46E5),
                      width: 1.2,
                    ),
                  ),
                  child: TextField(
                    controller: _inlineController,
                    focusNode: _inlineFocus,
                    maxLines: null,
                    style: const TextStyle(
                      fontFamily: _kSerifFamily,
                      fontSize: 11,
                      color: _kInkTitle,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                    ),
                    onSubmitted: (_) => _commitInlineEdit(),
                    onTapOutside: (_) => _commitInlineEdit(),
                  ),
                )
              : visual,
        ),
      ),
    );
  }
}
