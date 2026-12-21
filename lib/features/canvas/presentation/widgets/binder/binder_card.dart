import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/binder_payload.dart';
import 'package:varian/domain/models/node.dart';
import '../../../state/document_nodes_provider.dart';
import '../../../state/viewport_provider.dart';
import 'binder_scrap_handles.dart';
import 'binder_cover_painter.dart';
import 'binder_scrap_catalog.dart';
import 'binder_scrap_painter.dart';
import 'binder_turning_leaf.dart';

const _uuid = Uuid();

const _kInkTitle = Color(0xFF1B1B1B);
const _kInkAction = Color(0xFF686868);
const _kThumbTrack = Color(0xFFC5C6C3);

const _kSerifFamily = 'Georgia';
const _kSerifFallback = ['Times New Roman', 'Noto Serif', 'serif'];

/// Routes panel actions to mounted books in this editor, including books
/// behind IgnorePointer. Only the book knows its transformed paper bounds.
class BinderStickerTargets {
  final _books = <String, _BinderNodeState>{};

  void selectAt(String nodeId, Offset globalPosition) {
    _books[nodeId]?._selectAt(globalPosition);
  }

  bool insert(
    String nodeId,
    BinderScrapTemplate template, {
    Offset? globalPosition,
  }) => _books[nodeId]?._dropScrapAt(template, globalPosition) ?? false;
}

/// A canvas journal. Fractional positions represent a single physical leaf.
class BinderNode extends ConsumerStatefulWidget {
  final BinderStickerTargets? stickerTargets;
  final VoidCallback? onShowStickers;
  final CanvasNode node;
  final bool editable;
  final bool active;

  const BinderNode({
    super.key,
    required this.node,
    required this.editable,
    required this.active,
    this.stickerTargets,
    this.onShowStickers,
  });

  @override
  ConsumerState<BinderNode> createState() => _BinderNodeState();
}

class _BinderNodeState extends ConsumerState<BinderNode>
    with TickerProviderStateMixin {
  late final AnimationController _position;
  int? _localSpread;
  int? _destination;
  int? _dragBase;
  int? _turnPointer;
  double _dragStart = 0;
  double _dragDistance = 0;
  double _travel = 1;
  bool _tools = false;
  bool _quickEdit = false;
  bool _keyboardFocus = false;
  bool _pointerFocus = false;
  final _focus = FocusNode();
  // Camera smooth reset ("front") animation
  late final AnimationController _cameraAnim;
  // Acrylic heart charm pendulum sway
  late final AnimationController _charmAnim;

  BinderScrapCategory _trayCategory = BinderScrapCategory.ticketsReceipts;
  String? _selection;
  bool _replacing = false;
  String? get _selectedScrapId => _selection;
  set _selectedScrapId(String? value) {
    _selection = value;
    if (value == null) _quickEdit = false;
    _replacing = false;
  }

  String? _editingScrapId;
  bool _editingTitle = false;

  TextEditingController? _inlineController;
  FocusNode? _inlineFocus;
  final ScrollController _trayScroll = ScrollController();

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
  BinderScrap? _moving;
  Offset _grabOffset = Offset.zero;

  // Global key for converting pointer coordinates onto the book spread
  final GlobalKey _spreadKey = GlobalKey();
  final _spreadLink = LayerLink();

  BinderPayload get payload => widget.node.payload as BinderPayload;

  List<BinderPage> get spreads => payload.spreads.isEmpty
      ? const [BinderPage(id: 'spread-0')]
      : payload.spreads;

  int get currentSpread =>
      (_localSpread ?? payload.currentSpread).clamp(-1, spreads.length - 1);

  bool get isClosed => currentSpread < 0;

  bool get showTools => widget.active && widget.editable && _tools;
  BinderMode get mode => _quickEdit
      ? BinderMode.stick
      : showTools
      ? payload.mode
      : BinderMode.turn;
  bool get reduced => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    widget.stickerTargets?._books[widget.node.id] = this;
    _position = AnimationController.unbounded(
      vsync: this,
      value: currentSpread.toDouble(),
    );
    _cameraAnim = AnimationController(vsync: this, duration: AppMotion.smooth);
    _charmAnim = AnimationController(vsync: this, duration: AppMotion.settle)
      ..addListener(() {
        final t = _charmAnim.value;
        setState(() {
          _charmAngle = math.sin(t * math.pi * 4) * (1 - t) * 0.22;
        });
      });
  }

  @override
  void didUpdateWidget(covariant BinderNode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stickerTargets != widget.stickerTargets ||
        oldWidget.node.id != widget.node.id) {
      _detach(oldWidget);
      widget.stickerTargets?._books[widget.node.id] = this;
    }
    final oldP = oldWidget.node.payload as BinderPayload;
    if (!widget.active || !widget.editable) {
      _tools = false;
      _selectedScrapId = null;
      _moving = null;
      _draggingTemplate = null;
    }
    if (oldP.currentSpread != payload.currentSpread ||
        oldP.spreads.length != payload.spreads.length ||
        oldWidget.node.id != widget.node.id ||
        (oldWidget.active && !widget.active)) {
      _dragBase = _destination = _localSpread = null;
      if (_quickEdit) _selectedScrapId = null;
      _replacing = false;
      _position.value = currentSpread.toDouble();
    }
    if (_quickEdit && _findSelectedScrap() == null) _selectedScrapId = null;
  }

  void _detach(BinderNode book) {
    final books = book.stickerTargets?._books;
    if (books?[book.node.id] == this) books?.remove(book.node.id);
  }

  @override
  void dispose() {
    _detach(widget);
    _position.dispose();
    _focus.dispose();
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

  void _toggleTools() {
    if (!widget.active || !widget.editable || _dragBase != null) return;
    _commitInlineEdit();
    final closingTools = _tools;
    setState(() {
      _tools = !_tools && !_quickEdit;
      _selectedScrapId = null;
    });
    if (closingTools) _resetCameraFront();
  }

  void _setMode(BinderMode next) {
    _commitInlineEdit();
    if (next == BinderMode.turn) {
      if (_tools) _toggleTools();
      return;
    }
    setState(() {
      _tools = true;
      if (next != BinderMode.stick) _selectedScrapId = null;
    });
    if (next == BinderMode.stick) {
      _resetCameraFront();
      if (isClosed) {
        _settle(0, nextMode: next);
        return;
      }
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
    if (reduced) {
      _cameraAnim.value = 1;
    } else {
      _cameraAnim.forward(from: 0.0);
    }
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

  // The integer stops are the closed cover (-1) and each open spread.
  // An interrupted settle keeps its fractional position until the next drag.
  Future<void> _settle(
    int requested, {
    double velocity = 0,
    bool instant = false,
    BinderMode? nextMode,
  }) async {
    final target = requested.clamp(-1, spreads.length - 1);
    _destination = target;
    final distance = (target - _position.value).abs();
    final closing = target == -1 && distance > 1;
    final milliseconds = closing
        ? (AppMotion.smooth.inMilliseconds + (distance * 65).round()).clamp(
            300,
            850,
          )
        : (AppMotion.smooth.inMilliseconds *
                  math.sqrt(distance) /
                  (1 + velocity.abs() * 0.08))
              .round()
              .clamp(100, 300);
    if (instant || reduced || distance < 0.001) {
      _position.value = target.toDouble();
    } else {
      try {
        await _position
            .animateTo(
              target.toDouble(),
              duration: Duration(milliseconds: milliseconds),
              curve: closing || distance >= 0.99
                  ? Curves.easeInOutSine
                  : Curves.easeOutCubic,
            )
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted || _destination != target) return;
    _destination = null;
    if (target == -1 && !isClosed && !reduced && !instant) {
      _charmAnim.forward(from: 0);
    }
    setState(() {
      _localSpread = target;
      _selectedScrapId = null;
    });
    if (payload.currentSpread != target || nextMode != null) {
      _commitPayload(
        payload.copyWith(
          currentSpread: target,
          mode: nextMode,
          spreads: spreads,
        ),
      );
    }
  }

  void _focusFromPointer() {
    _pointerFocus = true;
    if (_keyboardFocus) setState(() => _keyboardFocus = false);
    _focus.requestFocus();
  }

  void _beginDrag(DragStartDetails details, double width) {
    _focusFromPointer();
    _dragBase = _destination ?? currentSpread;
    _position.stop();
    _destination = null;
    _dragStart = _position.value;
    _dragDistance = 0;
    _travel = width * 1.55;
  }

  void _drag(DragUpdateDetails details) {
    final base = _dragBase;
    if (base == null) return;
    _dragDistance -= details.delta.dx / _travel;
    final low = math.min(_dragStart, math.max(-1, base - 1).toDouble());
    final high = math.max(
      _dragStart,
      math.min(spreads.length - 1, base + 1).toDouble(),
    );
    if (!reduced) {
      _position.value = (_dragStart + _dragDistance).clamp(low, high);
    }
  }

  void _endDrag([DragEndDetails? details]) {
    final base = _dragBase;
    if (base == null) return;
    _dragBase = null;
    final speed = -(details?.primaryVelocity ?? 0) / _travel;
    final projected = _dragDistance + speed.clamp(-3.0, 3.0) * 0.10;
    final step = details == null || projected.abs() < 0.27
        ? 0
        : projected.sign.toInt();
    _settle(base + step, velocity: speed);
  }

  void _step(int delta, {bool instant = false}) {
    if (_dragBase != null) return;
    final base = _destination ?? currentSpread;
    final target = (base + delta).clamp(-1, spreads.length - 1);
    if (target != base) _settle(target, instant: instant);
  }

  void _closeBook() {
    _commitInlineEdit();
    if (_tools) _toggleTools();
    _settle(-1, nextMode: BinderMode.turn);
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

  // Follow the paint order from front to back. The spread transform includes
  // viewport zoom, canvas rotation and the binder camera.
  bool _selectAt(Offset globalPosition) {
    if (!widget.editable ||
        widget.node.locked ||
        !widget.node.visible ||
        isClosed ||
        mode != BinderMode.turn ||
        _dragBase != null ||
        _position.isAnimating) {
      return false;
    }
    final box = _spreadKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final point = box.globalToLocal(globalPosition);
    final page = spreads[currentSpread];
    for (final side in BinderPageSide.values.reversed) {
      for (final item in page.scrapsOn(side).reversed) {
        final delta =
            point -
            Offset(
              (item.x + (side == BinderPageSide.right ? 1 : 0)) * _pageW,
              item.y * _pageH,
            );
        final cos = math.cos(item.rotation);
        final sin = math.sin(item.rotation);
        if ((delta.dx * cos + delta.dy * sin).abs() <=
                item.baseWidth * item.scale / 2 &&
            (delta.dy * cos - delta.dx * sin).abs() <=
                item.baseHeight * item.scale / 2) {
          setState(() {
            _tools = false;
            _quickEdit = true;
            _selectedScrapId = item.id;
          });
          if (!widget.active) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && widget.active && _quickEdit) _focusFromPointer();
            });
          }
          return true;
        }
      }
    }
    return false;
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

  bool _dropScrapAt(BinderScrapTemplate template, Offset? globalPos) {
    if (isClosed ||
        !widget.editable ||
        widget.node.locked ||
        !widget.node.visible ||
        _position.isAnimating ||
        _dragBase != null) {
      return false;
    }
    final box = _spreadKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final local = globalPos == null
        ? Offset(box.size.width * .75, box.size.height * .5)
        : box.globalToLocal(globalPos);
    if (!(Offset.zero & box.size).contains(local)) return false;
    if (mode == BinderMode.stick && widget.active) _focusFromPointer();
    final target = _replacing && mode == BinderMode.stick
        ? _findSelectedScrap()
        : null;
    if (target != null) {
      _updateScrap(
        template.instantiate(
          id: target.id,
          side: target.side,
          x: target.x,
          y: target.y,
          zIndex: target.zIndex,
          rotation: target.rotation,
          scale: target.scale,
        ),
      );
      setState(() => _replacing = false);
      return true;
    }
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
      x: pageX,
      y: pageY,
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
    return true;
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
    if (!mounted || !widget.editable || isClosed || bytes.isEmpty) return;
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
    final scrap = _findSelectedScrap();
    final sticking = !isClosed && mode == BinderMode.stick;
    final canvasZoom = sticking && scrap != null
        ? ref.watch(viewportProvider.select((v) => v.zoom))
        : 1.0;
    final turning = mode == BinderMode.turn;
    return Focus(
      focusNode: _focus,
      canRequestFocus: widget.active,
      onFocusChange: (focused) {
        if (!mounted) return;
        setState(() => _keyboardFocus = focused && !_pointerFocus);
        if (!focused) _pointerFocus = false;
      },
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent || !widget.active) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (_editingTitle || _editingScrapId != null) {
          if (key != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
          _commitInlineEdit();
        } else if (key == LogicalKeyboardKey.escape && _replacing) {
          setState(() => _replacing = false);
        } else if (key == LogicalKeyboardKey.escape &&
            (showTools || _quickEdit)) {
          _toggleTools();
        } else if (key == LogicalKeyboardKey.keyE && widget.editable) {
          _toggleTools();
        } else if (scrap != null &&
            sticking &&
            (key == LogicalKeyboardKey.contextMenu ||
                (key == LogicalKeyboardKey.f10 &&
                    HardwareKeyboard.instance.isShiftPressed))) {
          final box =
              _spreadKey.currentContext?.findRenderObject() as RenderBox?;
          if (box != null) {
            _stickerMenu(
              scrap,
              box.localToGlobal(
                Offset(
                  (scrap.x + (scrap.side == BinderPageSide.right ? 1 : 0)) *
                      _pageW,
                  scrap.y * _pageH,
                ),
              ),
            );
          }
        } else if (scrap != null &&
            sticking &&
            (key == LogicalKeyboardKey.delete ||
                key == LogicalKeyboardKey.backspace)) {
          _deleteSelectedScrap();
        } else if (turning &&
            (key == LogicalKeyboardKey.arrowRight ||
                key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.space)) {
          _step(1, instant: true);
        } else if (turning && key == LogicalKeyboardKey.arrowLeft) {
          _step(-1, instant: true);
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Listener(
        onPointerDown: (event) {
          if (turning && event.buttons == kPrimaryButton) {
            _turnPointer ??= event.pointer;
          }
        },
        onPointerUp: (event) {
          if (event.pointer == _turnPointer) _turnPointer = null;
        },
        onPointerCancel: (event) {
          // A recognized drag can report an ordinary end on pointer loss.
          // Restore the starting spread before the recognizer settles it.
          if (event.pointer != _turnPointer) return;
          _turnPointer = null;
          _endDrag();
        },
        onPointerSignal: (signal) {
          if (signal is PointerScrollEvent && widget.active && !sticking) {
            _adjustZoom(-signal.scrollDelta.dy * 0.0018);
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            final top = showTools ? 48.0 : 0.0;
            final bottom = sticking && !_quickEdit
                ? 152.0
                : showTools
                ? 48.0
                : 0.0;
            final scale = math
                .min((w - 16) / 600, (h - top - bottom) / 380)
                .clamp(0.1, 2.5);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: top,
                  bottom: bottom,
                  child: Semantics(
                    label: payload.title,
                    increasedValue:
                        turning && currentSpread < spreads.length - 1
                        ? 'Spread ${currentSpread + 2} of ${spreads.length}'
                        : null,
                    decreasedValue: turning && !isClosed
                        ? currentSpread == 0
                              ? 'Closed'
                              : 'Spread $currentSpread of ${spreads.length}'
                        : null,
                    value: isClosed
                        ? 'Closed'
                        : 'Spread ${currentSpread + 1} of ${spreads.length}',
                    hint: widget.editable
                        ? 'Tap a sticker to edit it. Hold for tools. Use arrow keys to turn pages.'
                        : 'Use arrow keys to turn pages.',
                    onIncrease: turning && currentSpread < spreads.length - 1
                        ? () => _step(1)
                        : null,
                    onDecrease: turning && !isClosed ? () => _step(-1) : null,
                    child: MouseRegion(
                      cursor: turning || mode == BinderMode.orbit
                          ? SystemMouseCursors.grab
                          : MouseCursor.defer,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        onLongPress: widget.editable ? _toggleTools : null,
                        onDoubleTap: isClosed && widget.editable
                            ? _toggleTools
                            : null,
                        onHorizontalDragStart: turning
                            ? (d) => _beginDrag(d, _pageW * scale * _zoom)
                            : null,
                        onHorizontalDragUpdate: turning ? _drag : null,
                        onHorizontalDragEnd: turning ? _endDrag : null,
                        onHorizontalDragCancel: turning ? _endDrag : null,
                        onTapUp: (d) {
                          if (!widget.active) return;
                          _focusFromPointer();
                          if (turning && !isClosed) {
                            if (_selectAt(d.globalPosition)) return;
                            _step(d.localPosition.dx < w / 2 ? -1 : 1);
                          } else if (sticking) {
                            _commitInlineEdit();
                            setState(() => _selectedScrapId = null);
                          }
                        },
                        onPanStart: turning
                            ? null
                            : (d) {
                                _cameraAnim.stop();
                                _startYaw = _yaw;
                                _startPitch = _pitch;
                                _startPan = d.localPosition;
                              },
                        onPanUpdate: turning
                            ? null
                            : (d) {
                                if (sticking) {
                                  setState(() => _pan += d.delta / scale);
                                  return;
                                }
                                final delta = d.localPosition - _startPan;
                                setState(() {
                                  _yaw = (_startYaw + delta.dx * 0.0075).clamp(
                                    -1.35,
                                    1.35,
                                  );
                                  _pitch = (_startPitch - delta.dy * 0.0075)
                                      .clamp(-1.25, 1.25);
                                });
                              },
                        child: OverflowBox(
                          minWidth: 0,
                          maxWidth: double.infinity,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: Transform.scale(
                            scale: scale,
                            child: AnimatedBuilder(
                              animation: _position,
                              builder: (_, _) => _buildBook(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_keyboardFocus && !showTools)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _paper(
                        Text(
                          widget.editable
                              ? 'Arrow keys to turn · E to edit'
                              : 'Arrow keys to turn',
                          style: const TextStyle(color: _kInkTitle),
                        ),
                      ),
                    ),
                  ),
                if (sticking && scrap != null && _editingScrapId == null)
                  BinderScrapHandles(
                    key: ValueKey('handles-${scrap.id}'),
                    link: _spreadLink,
                    spreadKey: _spreadKey,
                    page: const Size(_pageW, _pageH),
                    scrap: _moving ?? scrap,
                    zoom: (scale * _zoom * canvasZoom).clamp(.2, 16.0),
                    preview: (s) => setState(() => _moving = s),
                    commit: _updateScrap,
                  ),
                if (_quickEdit && _replacing && scrap != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: scrap.y >= .5 ? 0 : null,
                    bottom: scrap.y < .5 ? 0 : null,
                    child: Center(child: _paper(_replacementPrompt())),
                  ),
                if (showTools) ...[
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _paper(
                        sticking && scrap != null && _replacing
                            ? _replacementPrompt()
                            : _buildEditableTitle(),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Center(
                      child: _paper(
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (sticking) _buildScrapTray(w),
                            _buildBottomModeBar(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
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
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _paper(Widget child) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(AppRadius.control),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: child,
    ),
  );

  Widget _button(String label, VoidCallback action, {bool active = false}) =>
      Semantics(
        button: true,
        selected: active,
        child: InkWell(
          onTap: action,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Container(
            constraints: const BoxConstraints(
              minWidth: AppControlSize.minimumHitTarget,
              minHeight: AppControlSize.minimumHitTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: _kSerifFamily,
                fontFamilyFallback: _kSerifFallback,
                color: active ? _kInkTitle : _kInkAction,
                fontSize: 13,
                decoration: active ? TextDecoration.underline : null,
              ),
            ),
          ),
        ),
      );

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
    return InkWell(
      onTap: _startInlineTitleEdit,
      child: SizedBox(
        height: 44,
        child: Center(
          widthFactor: 1,
          child: Text(
            payload.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: _kSerifFamily,
              fontFamilyFallback: _kSerifFallback,
              fontSize: 17,
              color: _kInkTitle,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _stickerMenu(BinderScrap item, Offset position) async {
    if (!widget.editable || !widget.active) return;
    setState(() => _selectedScrapId = item.id);
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(position) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final label in [
          'Replace sticker',
          'Edit text',
          'Bring forward',
          'Send backward',
          'Remove sticker',
        ])
          PopupMenuItem(value: label, child: Text(label)),
      ],
    );
    if (!mounted ||
        !widget.active ||
        !widget.editable ||
        _findSelectedScrap()?.id != item.id) {
      return;
    }
    switch (action) {
      case 'Replace sticker':
        setState(() => _replacing = true);
        widget.onShowStickers?.call();
      case 'Edit text':
        _startInlineScrapEdit(item);
      case 'Bring forward':
        _shiftScrapZ(1);
      case 'Send backward':
        _shiftScrapZ(-1);
      case 'Remove sticker':
        _deleteSelectedScrap();
    }
  }

  Widget _replacementPrompt() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'Choose a replacement sticker',
        style: TextStyle(color: _kInkTitle, fontSize: 13),
      ),
      _button('cancel', () => setState(() => _replacing = false)),
    ],
  );

  Widget _buildBottomModeBar() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button(
          'turn',
          () => _setMode(BinderMode.turn),
          active: mode == BinderMode.turn,
        ),
        _button(
          'stick',
          () => _setMode(BinderMode.stick),
          active: mode == BinderMode.stick,
        ),
        _button(
          'orbit',
          () => _setMode(BinderMode.orbit),
          active: mode == BinderMode.orbit,
        ),
        _button('−', () => _adjustZoom(-0.2)),
        _button('+', () => _adjustZoom(0.2)),
        _button('front', _resetCameraFront),
        if (!isClosed) _button('close', _closeBook),
        _button('done', _toggleTools),
      ],
    ),
  );

  Widget _buildScrapTray(double maxWidth) {
    final templates = BinderScrapCatalog.forCategory(_trayCategory);
    return SizedBox(
      width: math.min(maxWidth - 28, 560),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final cat in BinderScrapCategory.values)
                        _button(cat.label, () {
                          if (_trayScroll.hasClients) _trayScroll.jumpTo(0);
                          setState(() => _trayCategory = cat);
                        }, active: cat == _trayCategory),
                    ],
                  ),
                ),
              ),
              _button(
                '+ note',
                () => _addEditableNoteAt(BinderPageSide.right, 0.5, 0.5),
              ),
              _button('+ page', _addBlankSpread),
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

                  return Semantics(
                    label: t.label,
                    button: true,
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
                      onPanCancel: () => setState(() {
                        _draggingTemplate = null;
                        _dragPointerLocal = null;
                      }),
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.grab,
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
                          width: math.max(44, previewW),
                          child: Center(
                            child: SizedBox(
                              width: previewW,
                              height: previewH,
                              child: FittedBox(
                                child: SizedBox(
                                  width: t.width,
                                  height: t.height,
                                  child: CustomPaint(
                                    painter: BinderScrapPainter(scrap: sample),
                                  ),
                                ),
                              ),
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
        ],
      ),
    );
  }

  static const _pageW = 224.0;
  static const _pageH = 302.0;
  static const _rim = 9.0;

  Widget _buildBook() {
    final position = _position.value.clamp(-1.0, spreads.length - 1.0);
    final opening = (position + 1).clamp(0.0, 1.0);
    final index = math.max(0, position.floor());
    final progress = math.max(0.0, position - index);
    final right = progress > 0 ? index + 1 : index;
    final coverW = _pageW + _rim;
    final coverH = _pageH + _rim * 2;
    // Project both boards with one camera. At 90 degrees the outer edge
    // reaches 8/7 of its resting height, inside the available stage.
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, -1 / (8 * coverW))
      ..translateByDouble(_pan.dx, _pan.dy, 0, 1)
      ..scaleByDouble(_zoom, _zoom, 1, 1)
      ..rotateX(_pitch)
      ..rotateY(_yaw)
      ..translateByDouble(-coverW * 0.5 * (1 - opening), 0, 0, 1);
    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: SizedBox(
        width: coverW * 2,
        height: coverH,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final side in BinderPageSide.values)
              if (side == BinderPageSide.right || opening == 1)
                Positioned(
                  left: side == BinderPageSide.right ? coverW : 0,
                  top: 0,
                  width: coverW,
                  height: coverH,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          offset: Offset(1 - _yaw * 6, 5 + _pitch * 6),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      painter: BinderPlushLiningPainter(
                        liningColor: payload.liningColor,
                      ),
                    ),
                  ),
                ),
            Positioned(
              left: _rim,
              top: _rim,
              width: _pageW * 2,
              height: _pageH,
              child: CompositedTransformTarget(
                link: _spreadLink,
                key: _spreadKey,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (opening == 1) _pageStack(index, BinderPageSide.left),
                    _pageStack(right, BinderPageSide.right),
                    if (mode == BinderMode.stick &&
                        currentSpread == index &&
                        progress == 0 &&
                        opening == 1)
                      for (final side in BinderPageSide.values)
                        for (final scrap in spreads[index].scrapsOn(side))
                          _buildInteractiveScrap(
                            _moving?.id == scrap.id ? _moving! : scrap,
                            _pageW,
                            _pageH,
                          ),
                    if (progress > 0)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: BinderTurningLeaf(
                            key: ValueKey(index),
                            front: spreads[index],
                            back: spreads[right],
                            progress: progress,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (opening < 1) _buildHingedFrontCover(opening),
          ],
        ),
      ),
    );
  }

  Widget _pageStack(int index, BinderPageSide side) {
    final left = side == BinderPageSide.left;
    final page = spreads[index];
    final lining = left && page.id == binderFlyleafId;
    final count = left ? index : spreads.length - index - 1;
    final editing = mode == BinderMode.stick && currentSpread == index;
    return Positioned(
      left: left ? 0 : _pageW,
      top: 0,
      width: _pageW,
      height: _pageH,
      child: RepaintBoundary(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (!lining)
              for (var i = math.min(4, count); i > 0; i--)
                Transform.translate(
                  offset: Offset((left ? -1 : 1) * i * 1.6, i * 0.9),
                  child: Transform.rotate(
                    angle: (left ? 1 : -1) * i * 0.009,
                    alignment: left
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: SizedBox.expand(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: page.paperColor,
                          border: Border.all(
                            color: Colors.black.withValues(alpha: 0.12),
                            width: 0.7,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            for (var i = math.min(6, count); i > 0; i--)
              for (final scrap
                  in spreads[left ? index - i : index + i].scrapsOn(side))
                if (binderOverhangs(scrap, const Size(_pageW, _pageH), side))
                  _buildStaticScrap(scrap, _pageW, _pageH),
            if (left && index > 0)
              for (final scrap in spreads[index - 1].scrapsOn(
                BinderPageSide.right,
              ))
                if (binderOverhangs(
                  scrap,
                  const Size(_pageW, _pageH),
                  BinderPageSide.right,
                ))
                  _buildStaticScrap(scrap, _pageW, _pageH, reverse: true),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTapDown: editing && !_quickEdit
                    ? (d) => _addEditableNoteAt(
                        side,
                        d.localPosition.dx / _pageW,
                        d.localPosition.dy / _pageH,
                      )
                    : null,
                child: lining
                    ? null
                    : CustomPaint(
                        painter: BinderPaperGrainPainter(
                          paperColor: page.paperColor,
                          isLeftPage: left,
                        ),
                      ),
              ),
            ),
            if (editing && !_quickEdit && page.scrapsOn(side).isEmpty)
              const Center(
                child: IgnorePointer(
                  child: Text(
                    'Double-tap to write',
                    style: TextStyle(
                      fontFamily: _kSerifFamily,
                      fontSize: 13,
                      color: _kInkTitle,
                    ),
                  ),
                ),
              ),
            if (!editing)
              for (final s in page.scrapsOn(side))
                _buildStaticScrap(s, _pageW, _pageH),
          ],
        ),
      ),
    );
  }

  Widget _buildHingedFrontCover(double opening) {
    final angle = math.pi * opening;
    final lift = math.sin(angle);
    final coverW = _pageW + _rim;
    final inside = opening > 0.5;
    final face = inside
        ? Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              CustomPaint(
                painter: BinderPlushLiningPainter(
                  liningColor: payload.liningColor,
                ),
              ),
              Positioned(
                left: _rim,
                top: _rim,
                width: _pageW,
                height: _pageH,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [_pageStack(0, BinderPageSide.left)],
                ),
              ),
            ],
          )
        : CustomPaint(
            painter: BinderPlushCoverPainter(
              coverColor: payload.coverColor,
              charmColor: payload.charmColor,
              charmAngle: _charmAngle,
              lightShift: _yaw,
            ),
          );
    return Positioned(
      left: coverW,
      top: 0,
      width: coverW,
      height: _pageH + _rim * 2,
      child: IgnorePointer(
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            Transform(
              alignment: Alignment.centerLeft,
              transform: Matrix4.identity()..rotateY(-angle),
              child: Transform.flip(
                flipX: inside,
                child: RepaintBoundary(child: face),
              ),
            ),
            // The padded edge stays visible when the cover is edge-on.
            if (lift > 0)
              Positioned(
                left: 0,
                top: 2,
                bottom: 2,
                width: 7 * lift,
                child: Transform(
                  transform: Matrix4.identity()
                    ..translateByDouble(
                      coverW * math.cos(angle) - 3.5 * lift,
                      0,
                      coverW * lift,
                      1,
                    ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      gradient: LinearGradient(
                        colors: [
                          Color.lerp(payload.coverColor, Colors.black, .22)!,
                          payload.coverColor,
                          Color.lerp(payload.liningColor, Colors.white, .18)!,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStaticScrap(
    BinderScrap s,
    double pageW,
    double pageH, {
    bool reverse = false,
  }) {
    final sw = s.baseWidth * s.scale;
    final sh = s.baseHeight * s.scale;
    return Positioned(
      left: (reverse ? 1 - s.x : s.x) * pageW - sw * 0.5,
      top: s.y * pageH - sh * 0.5,
      width: sw,
      height: sh,
      child: Transform.rotate(
        angle: reverse ? -s.rotation : s.rotation,
        child: reverse && binderIsCutout(s)
            ? Opacity(
                opacity: .5,
                child: Transform.flip(flipX: true, child: _scrapArt(s, sw, sh)),
              )
            : reverse
            ? CustomPaint(
                painter: BinderScrapPainter(scrap: s, isReverseSide: true),
              )
            : _scrapArt(s, sw, sh),
      ),
    );
  }

  Widget _scrapArt(BinderScrap scrap, double sw, double sh) {
    Widget visual;
    final provider = binderImage(scrap);
    if (binderIsCutout(scrap)) {
      if (provider == null) return const Icon(Icons.broken_image_outlined);
      visual = Image(
        image: provider,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
      );
      if (scrap.kind == 'image_sticker' && sw != sh) {
        visual = FittedBox(
          fit: BoxFit.fill,
          child: SizedBox.square(dimension: sw, child: visual),
        );
      }
    } else if (scrap.imageDataUrl != null &&
        scrap.imageDataUrl!.startsWith('data:image/')) {
      visual = Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: BinderScrapPainter(scrap: scrap)),
          Positioned(
            left: sw * 0.08,
            top: sh * 0.065,
            width: sw * 0.84,
            height: sh * 0.68,
            child: provider == null
                ? const Icon(Icons.broken_image_outlined)
                : Image(
                    image: provider,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
          ),
        ],
      );
    } else {
      visual = CustomPaint(painter: BinderScrapPainter(scrap: scrap));
    }
    return visual;
  }

  Widget _buildInteractiveScrap(BinderScrap scrap, double pageW, double pageH) {
    final sw = scrap.baseWidth * scrap.scale;
    final sh = scrap.baseHeight * scrap.scale;
    final isEditing = _editingScrapId == scrap.id;
    final visual = _scrapArt(scrap, sw, sh);

    return Positioned(
      key: ValueKey(scrap.id),
      left:
          ((scrap.side == BinderPageSide.left ? 0 : 1) + scrap.x) * pageW -
          sw * 0.5,
      top: scrap.y * pageH - sh * 0.5,
      width: sw,
      height: sh,
      child: Transform.rotate(
        angle: scrap.rotation,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onSecondaryTapUp: isEditing
              ? null
              : (d) => _stickerMenu(scrap, d.globalPosition),
          onLongPressStart: isEditing
              ? null
              : (d) => _stickerMenu(scrap, d.globalPosition),
          onPanStart: isEditing
              ? null
              : (details) {
                  final box =
                      _spreadKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  if (box == null) return;
                  final center = Offset(
                    (scrap.x + (scrap.side == BinderPageSide.left ? 0 : 1)) *
                        pageW,
                    scrap.y * pageH,
                  );
                  _grabOffset =
                      box.globalToLocal(details.globalPosition) - center;
                  _focusFromPointer();
                  setState(() {
                    _selectedScrapId = scrap.id;
                    _moving = scrap;
                  });
                },
          onPanUpdate: isEditing
              ? null
              : (details) {
                  if (_moving?.id != scrap.id) return;
                  final box =
                      _spreadKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  if (box == null) return;
                  final point =
                      box.globalToLocal(details.globalPosition) - _grabOffset;
                  final right = point.dx >= pageW;
                  setState(
                    () => _moving = scrap.copyWith(
                      side: right ? BinderPageSide.right : BinderPageSide.left,
                      x: (point.dx / pageW - (right ? 1 : 0)).clamp(0.0, 1.0),
                      y: (point.dy / pageH).clamp(0.0, 1.0),
                    ),
                  );
                },
          onPanCancel: () => setState(() => _moving = null),
          onPanEnd: isEditing
              ? null
              : (_) {
                  final moving = _moving;
                  if (moving != null && moving.id == scrap.id) {
                    _updateScrap(moving);
                  }
                  setState(() => _moving = null);
                },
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
              : Semantics(
                  label:
                      BinderScrapCatalog.byKind(scrap.kind)?.label ??
                      (scrap.text.isEmpty ? 'Sticker' : scrap.text),
                  button: true,
                  selected: _selectedScrapId == scrap.id,
                  child: InkWell(
                    mouseCursor: _moving?.id == scrap.id
                        ? SystemMouseCursors.grabbing
                        : SystemMouseCursors.grab,
                    onTap: () {
                      _focusFromPointer();
                      setState(() => _selectedScrapId = scrap.id);
                    },
                    onDoubleTap: () => _startInlineScrapEdit(scrap),
                    child: visual,
                  ),
                ),
        ),
      ),
    );
  }
}
