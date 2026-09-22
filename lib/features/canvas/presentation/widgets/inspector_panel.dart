import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/features/ai/data/video_artifact_store.dart';
import 'package:varian/features/assets/data/asset_service.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';
import 'package:varian/features/canvas/presentation/dialogs/frame_preset_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/table_matrix_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/todo_list_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/column_card_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/component_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/sketch_card_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/annotation_pin_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_router.dart';
import 'package:varian/features/document/presentation/document_editor_screen.dart';
import 'package:varian/features/document/utils/document_paper_presets.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/media/image_crop_screen.dart';
import 'package:varian/features/media/embed_webview_screen.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/map_location_service.dart';
import 'package:varian/features/media/map_viewer_screen.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/link_card/presentation/link_card_inspector.dart';
import 'package:varian/features/link_card/state/link_preview_controller.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/drawing_payload.dart';
import '../../../../domain/models/model3d_payload.dart';
import '../../../model3d/presentation/model3d_inspector.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/rich_text.dart';
import '../../../../domain/models/vector_path_payload.dart';
import '../../../history/history_provider.dart';
import '../../state/document_nodes_provider.dart';
import '../../state/selection_provider.dart';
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

class _InspectorNumberInput extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _InspectorNumberInput({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final text = value % 1 == 0
        ? value.toInt().toString()
        : value.toStringAsFixed(1);

    void parse(String raw) {
      final parsed = double.tryParse(raw);
      if (parsed != null) onChanged(parsed);
    }

    return _InspectorTextField(
      value: text,
      label: label,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: parse,
      onSubmitted: parse,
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

class _ColorPickerDialog extends StatefulWidget {
  final BuildContext dialogContext;
  final String dialogLabel;
  final String title;
  final Color currentColor;
  final ValueChanged<Color> onColorChanged;

  const _ColorPickerDialog({
    required this.dialogContext,
    required this.dialogLabel,
    required this.title,
    required this.currentColor,
    required this.onColorChanged,
  });

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  static const _channelKeys = ['r', 'g', 'b', 'h', 's', 'v'];
  static final _hexInputPattern = RegExp(r'^#?[0-9A-F]{0,8}$');
  static final _completeHexPattern = RegExp(
    r'^#?(?:[0-9A-F]{3}|[0-9A-F]{6}|[0-9A-F]{8})$',
  );
  static final _hexInputFormatter = TextInputFormatter.withFunction((
    oldValue,
    newValue,
  ) {
    final text = newValue.text.toUpperCase();
    if (!_hexInputPattern.hasMatch(text)) return oldValue;
    return newValue.copyWith(text: text);
  });

  late HSVColor _hsvColor;
  late final TextEditingController _hexController;
  late final Map<String, TextEditingController> _channelControllers;
  bool _hexHasError = false;
  bool _syncingHexController = false;
  bool _syncingChannelControllers = false;

  @override
  void initState() {
    super.initState();
    _hsvColor = HSVColor.fromColor(widget.currentColor);
    _hexController = TextEditingController(text: _hexValue);
    _channelControllers = {
      for (final channel in _channelKeys)
        channel: TextEditingController(text: _channelValue(channel)),
    };
  }

  @override
  void dispose() {
    _hexController.dispose();
    for (final controller in _channelControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String get _hexValue =>
      colorToHex(_hsvColor.toColor(), includeHashSign: true, enableAlpha: true);

  String _channelValue(String channel) {
    final color = _hsvColor.toColor();
    return switch (channel) {
      'r' => '${(color.r * 255).round()}',
      'g' => '${(color.g * 255).round()}',
      'b' => '${(color.b * 255).round()}',
      'h' => '${_hsvColor.hue.round()}',
      's' => '${(_hsvColor.saturation * 100).round()}',
      'v' => '${(_hsvColor.value * 100).round()}',
      _ => '',
    };
  }

  void _syncChannelValues() {
    _syncingChannelControllers = true;
    for (final channel in _channelKeys) {
      final controller = _channelControllers[channel]!;
      final value = _channelValue(channel);
      if (controller.text == value) continue;
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    _syncingChannelControllers = false;
  }

  void _handleChannelChanged(String channel, String rawValue) {
    if (_syncingChannelControllers) return;
    final parsed = int.tryParse(rawValue);
    if (parsed == null || parsed.toString() == _channelValue(channel)) {
      return;
    }

    if (channel == 'r' || channel == 'g' || channel == 'b') {
      final current = _hsvColor.toColor();
      final red = channel == 'r'
          ? parsed.clamp(0, 255).toInt()
          : (current.r * 255).round();
      final green = channel == 'g'
          ? parsed.clamp(0, 255).toInt()
          : (current.g * 255).round();
      final blue = channel == 'b'
          ? parsed.clamp(0, 255).toInt()
          : (current.b * 255).round();
      _setHsvColor(
        HSVColor.fromColor(
          Color.from(
            alpha: _hsvColor.alpha,
            red: red / 255,
            green: green / 255,
            blue: blue / 255,
          ),
        ),
      );
      return;
    }

    final bounded = switch (channel) {
      'h' => parsed.clamp(0, 360).toDouble(),
      's' || 'v' => parsed.clamp(0, 100) / 100,
      _ => null,
    };
    if (bounded == null) return;

    _setHsvColor(switch (channel) {
      'h' => _hsvColor.withHue(bounded),
      's' => _hsvColor.withSaturation(bounded),
      'v' => _hsvColor.withValue(bounded),
      _ => _hsvColor,
    });
  }

  void _restoreChannelValue(String channel) {
    final controller = _channelControllers[channel]!;
    final value = _channelValue(channel);
    if (controller.text == value) return;

    _syncingChannelControllers = true;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _syncingChannelControllers = false;
  }

  void _syncHexValue(Color color) {
    final value = colorToHex(color, includeHashSign: true, enableAlpha: true);
    if (_hexController.text == value) return;

    _syncingHexController = true;
    _hexController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _syncingHexController = false;
  }

  void _setHsvColor(HSVColor color) {
    if (!mounted) return;
    final nextColor = color.toColor();
    setState(() {
      _hsvColor = color;
      _hexHasError = false;
    });
    _syncHexValue(nextColor);
    _syncChannelValues();
    widget.onColorChanged(nextColor);
  }

  void _handleHexChanged(String rawValue) {
    if (_syncingHexController) return;

    final value = rawValue.trim().toUpperCase();
    final color = _completeHexPattern.hasMatch(value)
        ? colorFromHex(value)
        : null;
    if (color == null) {
      final hasError = value.isNotEmpty;
      if (_hexHasError != hasError) {
        setState(() => _hexHasError = hasError);
      }
      return;
    }

    _setHsvColor(HSVColor.fromColor(color));
  }

  void _adjustHue(double delta) {
    final hue = (_hsvColor.hue + delta) % 360;
    _setHsvColor(_hsvColor.withHue(hue < 0 ? hue + 360 : hue));
  }

  void _adjustAlpha(double delta) {
    final alpha = (_hsvColor.alpha + delta).clamp(0.0, 1.0).toDouble();
    _setHsvColor(_hsvColor.withAlpha(alpha));
  }

  void _adjustValue(double delta) {
    final value = (_hsvColor.value + delta).clamp(0.0, 1.0).toDouble();
    _setHsvColor(_hsvColor.withValue(value));
  }

  Widget _buildSlider({
    required BuildContext context,
    required String label,
    required String value,
    required String increasedValue,
    required String decreasedValue,
    required Widget slider,
    required VoidCallback onIncrease,
    required VoidCallback onDecrease,
  }) {
    final tokens = context.theme.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Text(value, style: TextStyle(color: tokens.text, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 2),
        Semantics(
          container: true,
          slider: true,
          label: label,
          value: value,
          increasedValue: increasedValue,
          decreasedValue: decreasedValue,
          onIncrease: onIncrease,
          onDecrease: onDecrease,
          child: SizedBox(height: 32, child: slider),
        ),
      ],
    );
  }

  Widget _buildChannelField(String group, String channel) {
    final channelName = '$group ${channel.toUpperCase()} channel';
    final fieldLabel = switch (channel) {
      'h' => 'H°',
      's' || 'v' => '${channel.toUpperCase()}%',
      _ => channel.toUpperCase(),
    };
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(
          right: channel == 'b' || channel == 'v' ? 0 : 6,
        ),
        child: Semantics(
          container: true,
          label: channelName,
          textField: true,
          child: UiTextField(
            key: ValueKey('color-picker-$channel'),
            controller: _channelControllers[channel],
            label: fieldLabel,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: false,
              signed: false,
            ),
            textInputAction: channel == 'v'
                ? TextInputAction.done
                : TextInputAction.next,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            onChanged: (value) => _handleChannelChanged(channel, value),
            onSubmitted: (_) => _restoreChannelValue(channel),
          ),
        ),
      ),
    );
  }

  Widget _buildChannelGroup(
    BuildContext context,
    String label,
    List<String> channels,
  ) {
    final tokens = context.theme.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final channel in channels) _buildChannelField(label, channel),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final color = _hsvColor.toColor();
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(420.0, math.max(0.0, size.width - 80));
    final dialogMaxHeight = math.max(0.0, size.height - 48);
    final hue = _hsvColor.hue.round();
    final saturation = (_hsvColor.saturation * 100).round();
    final value = (_hsvColor.value * 100).round();
    final alpha = (color.a * 100).round();

    return FDialog(
      semanticsLabel: widget.dialogLabel,
      constraints: BoxConstraints(minWidth: 0, maxWidth: dialogWidth),
      builder: (context, style) => SizedBox(
        width: dialogWidth,
        child: Padding(
          padding: EdgeInsets.all(tokens.spacing * 2),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: dialogMaxHeight),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style.titleTextStyle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          border: Border.all(color: tokens.panelBorder),
                        ),
                        child: const SizedBox(width: 28, height: 28),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _hexValue,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 11,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    container: true,
                    button: true,
                    label: 'Color area',
                    value: 'Saturation $saturation%, value $value%',
                    increasedValue:
                        'Saturation $saturation%, value ${math.min(100, value + 5)}%',
                    decreasedValue:
                        'Saturation $saturation%, value ${math.max(0, value - 5)}%',
                    hint: 'Adjust saturation and value',
                    onIncrease: () => _adjustValue(0.05),
                    onDecrease: () => _adjustValue(-0.05),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(color: tokens.panelBorder),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: InspectorColorPickerArea(
                            hsvColor: _hsvColor,
                            onColorChanged: _setHsvColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildSlider(
                    context: context,
                    label: 'Hue',
                    value: '$hue°',
                    increasedValue: '${(hue + 1) % 360}°',
                    decreasedValue: '${hue == 0 ? 359 : hue - 1}°',
                    slider: InspectorColorPickerSlider(
                      trackType: TrackType.hue,
                      hsvColor: _hsvColor,
                      onColorChanged: _setHsvColor,
                    ),
                    onIncrease: () => _adjustHue(1),
                    onDecrease: () => _adjustHue(-1),
                  ),
                  const SizedBox(height: 12),
                  _buildSlider(
                    context: context,
                    label: 'Alpha',
                    value: '$alpha%',
                    increasedValue: '${math.min(100, alpha + 1)}%',
                    decreasedValue: '${math.max(0, alpha - 1)}%',
                    slider: InspectorColorPickerSlider(
                      trackType: TrackType.alpha,
                      hsvColor: _hsvColor,
                      onColorChanged: _setHsvColor,
                    ),
                    onIncrease: () => _adjustAlpha(0.01),
                    onDecrease: () => _adjustAlpha(-0.01),
                  ),
                  const SizedBox(height: 16),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(color: tokens.panelBorder),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spacing * 1.5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildChannelGroup(context, 'RGB', [
                              'r',
                              'g',
                              'b',
                            ]),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildChannelGroup(context, 'HSV', [
                              'h',
                              's',
                              'v',
                            ]),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    container: true,
                    label: 'HEX color input',
                    textField: true,
                    child: UiTextField(
                      key: const ValueKey('color-picker-hex'),
                      controller: _hexController,
                      label: 'HEX',
                      hint: '#AARRGGBB',
                      description: _hexHasError
                          ? 'Use 3, 6, or 8 hexadecimal digits.'
                          : 'Use 3, 6, or 8 digits; 8 digits include alpha.',
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [_hexInputFormatter],
                      onChanged: _handleHexChanged,
                      onSubmitted: _handleHexChanged,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: UiButton(
                      semanticsLabel: 'Done',
                      onPressed: () => Navigator.of(widget.dialogContext).pop(),
                      variant: FButtonVariant.primary,
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class InspectorPanel extends ConsumerWidget {
  final double width;
  final ValueChanged<CanvasNode>? onResetModel3d;
  final ValueChanged<CanvasNode>? onRetryModel3d;
  final Future<void> Function(CanvasNode node)? onReplaceModel3d;

  const InspectorPanel({
    super.key,
    this.width = 280,
    this.onResetModel3d,
    this.onRetryModel3d,
    this.onReplaceModel3d,
  });

  Widget _mapNumberField(
    String label,
    double value,
    bool Function(double) validator,
    ValueChanged<double> onValid,
  ) => _buildNumberInput(label, value, (parsed) {
    if (validator(parsed)) onValid(parsed);
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.theme.appTokens;
    final selectedIds = ref.watch(selectionProvider);
    final nodes = ref.watch(documentNodesProvider);
    final edges = ref.watch(documentEdgesProvider);

    Widget emptySelection() => Container(
      width: width,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(left: BorderSide(color: tokens.panelBorder, width: 1.2)),
      ),
      child: const UiEmptyState(
        icon: Icons.tune_outlined,
        title: 'NO SELECTION',
        message: 'Pick an element to adjust parameters',
      ),
    );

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
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: tokens.panel,
          border: Border(
            left: BorderSide(color: tokens.panelBorder, width: 1.2),
          ),
        ),
        child: ListView(
          children: [
            _buildConnectorHeader(context, ref, selectedEdge),
            Divider(color: tokens.panelBorder, height: 20),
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

    return Container(
      width: width,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(left: BorderSide(color: tokens.panelBorder, width: 1.2)),
      ),
      child: ListView(
        children: [
          if (isMultiSelection) ...[
            _buildMultiSelectHeader(context, ref, selectedIds.toList()),
            Divider(color: tokens.panelBorder, height: 20),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: tokens.panelBorder),
                    ),
                    child: Text(
                      selectedNode.type.name.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.accent,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
                UiIconButton(
                  tooltip: selectedNode.locked
                      ? 'Unlock object'
                      : 'Lock object',
                  icon: selectedNode.locked ? Icons.lock : Icons.lock_open,
                  onPressed: () {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          selectedNode.copyWith(locked: !selectedNode.locked),
                        );
                  },
                ),
                UiIconButton(
                  tooltip: 'Object History',
                  icon: Icons.history,
                  onPressed: () =>
                      _showNodeHistoryDialog(context, ref, selectedNode),
                ),
              ],
            ),
            Divider(color: tokens.panelBorder, height: 20),
          ],
          _buildTidyBoardSection(
            context,
            ref,
            selectedIds.toList(),
            selectedNodeCount: selectedNodeCount,
            selectedFrame: selectedFrame,
            hasFrameChildren: hasFrameChildren,
          ),
          Divider(color: tokens.panelBorder, height: 20),
          if (!isMultiSelection) ...[
            _buildTransformSection(context, ref, selectedNode),
            if (selectedNode.pins.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildUniversalPinsSection(context, ref, selectedNode),
            ],
            const SizedBox(height: 16),
            _buildPayloadControls(context, ref, selectedNode),
          ],
        ],
      ),
    );
  }

  Widget _buildUniversalPinsSection(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.theme.appTokens;
    final unresolvedCount = node.pins.where((p) => !p.isResolved).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'PINNED ANNOTATIONS',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: unresolvedCount > 0 ? tokens.danger : tokens.success,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${node.pins.length} pins ($unresolvedCount open)',
                style: TextStyle(
                  color: tokens.handle,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...List.generate(node.pins.length, (idx) {
          final pin = node.pins[idx];
          final pinColor = pin.isResolved
              ? tokens.success
              : (pin.status == AnnotationPinStatus.issue
                    ? tokens.danger
                    : pin.color);

          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(4),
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
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pin.text.isNotEmpty
                            ? pin.text
                            : 'Pin #${idx + 1} (No description)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: pin.isResolved ? Colors.white54 : Colors.white,
                          fontSize: 11,
                          decoration: pin.isResolved
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      Text(
                        'By ${pin.author} • ${pin.status.name.toUpperCase()}',
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
                UiIconButton(
                  icon: Icons.edit,
                  tooltip: 'Edit Pin',
                  size: FButtonSizeVariant.sm,
                  onPressed: () {
                    showUiDialog(
                      context: context,
                      builder: (ctx) => AnnotationPinEditorDialog(
                        pin: pin,
                        pinIndex: idx,
                        onSave: (updatedPin) {
                          final newPins = List<ImageAnnotationPin>.from(
                            node.pins,
                          );
                          newPins[idx] = updatedPin;
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(node.copyWith(pins: newPins));
                        },
                        onDelete: () {
                          final newPins = List<ImageAnnotationPin>.from(
                            node.pins,
                          )..removeAt(idx);
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(node.copyWith(pins: newPins));
                        },
                      ),
                    );
                  },
                ),
                UiIconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'Delete Pin',
                  variant: FButtonVariant.destructive,
                  size: FButtonSizeVariant.sm,
                  onPressed: () {
                    final newPins = List<ImageAnnotationPin>.from(node.pins)
                      ..removeAt(idx);
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(node.copyWith(pins: newPins));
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
    final tokens = context.theme.appTokens;
    return Row(
      children: [
        Flexible(
          child: Text(
            '${selectedIds.length} ITEMS SELECTED',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.accent,
              fontWeight: FontWeight.bold,
              fontSize: 11,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: UiButton(
              onPressed: () {
                final groupId = ref
                    .read(documentNodesProvider.notifier)
                    .groupNodes(selectedIds);
                if (groupId != null) {
                  ref.read(selectionProvider.notifier).select(groupId);
                }
              },
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              prefix: const Icon(Icons.folder_outlined),
              child: const Text('Group (Ctrl+G)'),
            ),
          ),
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
    final tokens = context.theme.appTokens;
    final canAlign = selectedNodeCount >= 2;
    final canDistribute = selectedNodeCount >= 3;
    final framePayload = selectedFrame?.payload;
    final frameHasAutoLayout =
        framePayload is FramePayload &&
        framePayload.layoutDirection != AutoLayoutDirection.none;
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
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildIconButton(
              icon: Icons.align_horizontal_left,
              tooltip: 'Align Left',
              onPressed: canAlign
                  ? () => notifier.alignNodes(selectedIds, AlignmentType.left)
                  : null,
            ),
            _buildIconButton(
              icon: Icons.align_horizontal_center,
              tooltip: 'Align Horizontal Center',
              onPressed: canAlign
                  ? () => notifier.alignNodes(selectedIds, AlignmentType.center)
                  : null,
            ),
            _buildIconButton(
              icon: Icons.align_horizontal_right,
              tooltip: 'Align Right',
              onPressed: canAlign
                  ? () => notifier.alignNodes(selectedIds, AlignmentType.right)
                  : null,
            ),
            _buildIconButton(
              icon: Icons.align_vertical_top,
              tooltip: 'Align Top',
              onPressed: canAlign
                  ? () => notifier.alignNodes(selectedIds, AlignmentType.top)
                  : null,
            ),
            _buildIconButton(
              icon: Icons.align_vertical_center,
              tooltip: 'Align Vertical Middle',
              onPressed: canAlign
                  ? () => notifier.alignNodes(selectedIds, AlignmentType.middle)
                  : null,
            ),
            _buildIconButton(
              icon: Icons.align_vertical_bottom,
              tooltip: 'Align Bottom',
              onPressed: canAlign
                  ? () => notifier.alignNodes(selectedIds, AlignmentType.bottom)
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: UiButton(
                  onPressed: canDistribute
                      ? () => notifier.distributeNodes(
                          selectedIds,
                          DistributionType.horizontal,
                        )
                      : null,
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  prefix: const Icon(Icons.horizontal_distribute, size: 14),
                  semanticsLabel: 'Distribute Horizontally',
                  child: const Text('Distribute H'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: UiButton(
                  onPressed: canDistribute
                      ? () => notifier.distributeNodes(
                          selectedIds,
                          DistributionType.vertical,
                        )
                      : null,
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  prefix: const Icon(Icons.vertical_distribute, size: 14),
                  semanticsLabel: 'Distribute Vertically',
                  child: const Text('Distribute V'),
                ),
              ),
            ),
          ],
        ),
        if (selectedFrame != null) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: UiButton(
                onPressed: canApplyAutoLayout
                    ? () => notifier.applyAutoLayoutToFrame(selectedFrame.id)
                    : null,
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.auto_awesome_motion, size: 14),
                semanticsLabel: autoLayoutTooltip,
                child: const Text('Apply Auto Layout'),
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
    final tokens = context.theme.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'COORDINATES & SIZE',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('X', node.x, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(x: val));
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildNumberInput('Y', node.y, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(y: val));
              }),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('W', node.width, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(width: val));
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildNumberInput('H', node.height, (val) {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(height: val));
              }),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Opacity',
              style: TextStyle(color: tokens.textMuted, fontSize: 12),
            ),
            Expanded(
              child: _buildForuiSlider(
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
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ],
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

  Widget _buildPayloadControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
  ) {
    final tokens = context.theme.appTokens;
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
    } else if (node.payload is ShapePayload) {
      final payload = node.payload as ShapePayload;
      final isRectangle = node.type == NodeType.rectangle;
      final isEllipse = node.type == NodeType.ellipse;
      final isDiamond = node.type == NodeType.diamond;
      final isCylinder = node.type == NodeType.cylinder;
      final isParallelogram = node.type == NodeType.parallelogram;
      final isLineOrArrow =
          node.type == NodeType.line || node.type == NodeType.arrow;
      final supportsRichShape =
          isRectangle ||
          isEllipse ||
          isDiamond ||
          isCylinder ||
          isParallelogram ||
          isLineOrArrow;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isLineOrArrow) ...[
            const Text(
              'SURFACE & CORNERS',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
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
              const SizedBox(height: 8),
              _InspectorSelect<FillType>(
                label: 'Fill Type',
                value: payload.fillType,
                options: const [
                  (FillType.solid, 'Solid'),
                  (FillType.linearGradient, 'Linear Gradient'),
                  (FillType.radialGradient, 'Radial Gradient'),
                  (FillType.angularGradient, 'Angular Gradient'),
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
              if (payload.fillType != FillType.solid) ...[
                const SizedBox(height: 6),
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
              ],
              const SizedBox(height: 8),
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
            ],
          ] else ...[
            const Text(
              'LINE ROUTING & CAPS',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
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
              const SizedBox(height: 8),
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
            const SizedBox(height: 8),
            _InspectorSelect<LineMarker>(
              label: 'Start Cap',
              value: payload.startMarker,
              options: const [
                (LineMarker.none, 'None ───'),
                (LineMarker.arrow, 'Arrow 🡐'),
                (LineMarker.circle, 'Circle ●'),
                (LineMarker.diamond, 'Diamond ◆'),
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
            const SizedBox(height: 8),
            _InspectorSelect<LineMarker>(
              label: 'End Cap',
              value: payload.endMarker,
              options: const [
                (LineMarker.none, 'None ───'),
                (LineMarker.arrow, 'Arrow 🡒'),
                (LineMarker.circle, 'Circle ●'),
                (LineMarker.diamond, 'Diamond ◆'),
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
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Independent Corners',
                    style: TextStyle(color: Color(0xFFE5E5E5), fontSize: 11),
                  ),
                ),
                FSwitch(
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
            const SizedBox(height: 4),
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
                  const SizedBox(width: 6),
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
              const SizedBox(height: 6),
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
                  const SizedBox(width: 6),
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
            const SizedBox(height: 12),
            const Text(
              'ARC / DONUT',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            _buildNumberInput('Start Angle', payload.startAngle, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(startAngle: val % 360.0),
                    ),
                  );
            }),
            const SizedBox(height: 6),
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
            const SizedBox(height: 6),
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
            const SizedBox(height: 8),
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
            const SizedBox(height: 12),
            const Text(
              'STORAGE TIERS & CAP',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 6),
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
            const SizedBox(height: 6),
            _buildBranchInput('Status Badge', payload.badgeText, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(badgeText: val)),
                  );
            }),
          ] else if (isParallelogram) ...[
            const SizedBox(height: 12),
            const Text(
              'SKEW & DATA I/O',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 6),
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
            const SizedBox(height: 6),
            _InspectorSelect<String>(
              label: 'I/O Direction',
              value: payload.ioType.isEmpty ? 'none' : payload.ioType,
              options: const [
                ('none', 'None'),
                ('input', '📥 Input'),
                ('output', '📤 Output'),
                ('io', '🔄 I/O'),
                ('stream', '📡 Stream'),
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
            const SizedBox(height: 6),
            _buildBranchInput('Data Schema', payload.subText, (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(subText: val)),
                  );
            }),
          ],
          const SizedBox(height: 16),
          const Text(
            'BORDER / STROKE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          _buildColorPickerTile(context, 'Stroke Color', payload.stroke, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(stroke: newColor)),
                );
          }),
          const SizedBox(height: 8),
          _buildNumberInput('Stroke Width', payload.strokeWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      strokeWidth: val.clamp(0.0, 100.0),
                    ),
                  ),
                );
          }),
          if (supportsRichShape) ...[
            const SizedBox(height: 8),
            _InspectorSelect<StrokeStyle>(
              label: 'Stroke Style',
              value: payload.strokeStyle,
              options: const [
                (StrokeStyle.solid, 'Solid ───'),
                (StrokeStyle.dashed, 'Dashed ╌╌╌'),
                (StrokeStyle.dotted, 'Dotted ···'),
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
            const SizedBox(height: 16),
            const Text(
              'EFFECTS',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Drop Shadow',
                    style: TextStyle(color: Color(0xFFE5E5E5), fontSize: 11),
                  ),
                ),
                FSwitch(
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
              const SizedBox(height: 6),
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
              const SizedBox(height: 6),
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
              const SizedBox(height: 6),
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
                  const SizedBox(width: 6),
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
            const SizedBox(height: 16),
            const Text(
              'EMBEDDED LABEL',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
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
              const SizedBox(height: 8),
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
              const SizedBox(height: 8),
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
            ],
            if (isDiamond) ...[
              const SizedBox(height: 16),
              const Text(
                'BRANCH LABELS',
                style: TextStyle(
                  color: Color(0xFFA1A1A1),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 8),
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
                  const SizedBox(width: 6),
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
              const SizedBox(height: 6),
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
                  const SizedBox(width: 6),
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
          const Text(
            'TYPOGRAPHY & FONT',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          _buildTypographyControls(context, ref, node, payload),
        ],
      );
    } else if (node.payload is StickyNotePayload) {
      final payload = node.payload as StickyNotePayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'MEMO NOTE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          _buildColorPickerTile(context, 'Text Color', payload.textColor, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(textColor: newColor)),
                );
          }),
          const SizedBox(height: 8),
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
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in [
                    (TextAlign.left, Icons.format_align_left),
                    (TextAlign.center, Icons.format_align_center),
                    (TextAlign.right, Icons.format_align_right),
                  ])
                    UiIconButton(
                      icon: entry.$2,
                      tooltip: 'Align ${entry.$1.name}',
                      selected: payload.textAlign == entry.$1,
                      variant: payload.textAlign == entry.$1
                          ? FButtonVariant.primary
                          : FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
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
          const Text(
            'VECTOR PATH',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          _buildColorPickerTile(context, 'Stroke Color', payload.stroke, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(stroke: newColor)),
                );
          }),
          const SizedBox(height: 8),
          _buildColorPickerTile(context, 'Fill Color', payload.fill, (
            newColor,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(fill: newColor)),
                );
          }),
          const SizedBox(height: 8),
          _buildNumberInput('Stroke Width', payload.strokeWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(strokeWidth: val)),
                );
          }),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Closed Path',
                  style: TextStyle(color: Color(0xFFE5E5E5), fontSize: 11),
                ),
              ),
              FSwitch(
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
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Gradient Fill',
                  style: TextStyle(color: Color(0xFFE5E5E5), fontSize: 11),
                ),
              ),
              FSwitch(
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
            const SizedBox(height: 8),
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
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              variant: FButtonVariant.outline,
              prefix: const Icon(Icons.code, size: 14),
              onPressed: () {
                if (payload.points.isEmpty) return;
                final sb = StringBuffer(
                  'M ${payload.points.first.point.dx.toStringAsFixed(1)} ${payload.points.first.point.dy.toStringAsFixed(1)} ',
                );
                for (int i = 0; i < payload.points.length - 1; i++) {
                  final p1 = payload.points[i];
                  final p2 = payload.points[i + 1];
                  final cp1 = p1.point + p1.handleOut;
                  final cp2 = p2.point + p2.handleIn;
                  sb.write(
                    'C ${cp1.dx.toStringAsFixed(1)} ${cp1.dy.toStringAsFixed(1)}, ${cp2.dx.toStringAsFixed(1)} ${cp2.dy.toStringAsFixed(1)}, ${p2.point.dx.toStringAsFixed(1)} ${p2.point.dy.toStringAsFixed(1)} ',
                  );
                }
                if (payload.isClosed && payload.points.length > 2) {
                  sb.write('Z');
                }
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
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Smooth Stroke Curve',
                style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
              ),
              Transform.scale(
                scale: 0.8,
                child: FSwitch(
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
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  variant: FButtonVariant.outline,
                  prefix: const Icon(Icons.undo, size: 14),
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
              const SizedBox(width: 8),
              Expanded(
                child: UiButton(
                  variant: FButtonVariant.destructive,
                  prefix: const Icon(Icons.delete_outline, size: 14),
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
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              prefix: const Icon(Icons.edit_note, size: 16),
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
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              variant: FButtonVariant.outline,
              prefix: const Icon(Icons.auto_awesome, size: 14),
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
      final payload = node.payload as ComponentPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                payload.isMaster
                    ? 'MAIN COMPONENT (❖)'
                    : 'COMPONENT INSTANCE (◇)',
                style: const TextStyle(
                  color: Color(0xFFA1A1A1),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              UiButton(
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.tune, size: 12),
                onPressed: () {
                  ComponentEditorModal.show(
                    context,
                    node: node,
                    onUpdate: (updated) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(updated);
                    },
                  );
                },
                child: const Text('Configure'),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Master vs Instance Type Chip Row
          Row(
            children: [
              Expanded(
                child: UiButton(
                  variant: payload.isMaster
                      ? FButtonVariant.primary
                      : FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPressed: () {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(isMaster: true),
                          ),
                        );
                  },
                  child: const Text('❖ Main'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: UiButton(
                  variant: !payload.isMaster
                      ? FButtonVariant.primary
                      : FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPressed: () {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(isMaster: false),
                          ),
                        );
                  },
                  child: const Text('◇ Instance'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Component Name Input
          _InspectorTextField(
            value: payload.componentName,
            label: 'Component Name',
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      name: val.trim().isEmpty ? 'Component' : val.trim(),
                      payload: payload.copyWith(componentName: val),
                    ),
                  );
            },
          ),
          const SizedBox(height: 8),

          // Component Properties List (Figma Props Inspector)
          if (payload.properties.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'COMPONENT PROPERTIES',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            ...payload.properties.map((prop) {
              final val =
                  payload.propertyValues[prop.name] ?? prop.defaultValue;
              if (prop.type == ComponentPropType.boolean) {
                final boolVal = val is bool ? val : true;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        prop.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    FSwitch(
                      value: boolVal,
                      onChange: (newB) {
                        final updatedMap = Map<String, dynamic>.from(
                          payload.propertyValues,
                        );
                        updatedMap[prop.name] = newB;
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  propertyValues: updatedMap,
                                ),
                              ),
                            );
                      },
                    ),
                  ],
                );
              } else if (prop.type == ComponentPropType.variant) {
                final current = prop.options.contains(val)
                    ? val.toString()
                    : (prop.options.isNotEmpty ? prop.options.first : null);
                final options = [
                  for (final option in prop.options) (option, option),
                ];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _InspectorSelect<String>(
                    label: prop.name,
                    value: current,
                    options: options,
                    onChanged: (newOpt) {
                      final updatedMap = Map<String, dynamic>.from(
                        payload.propertyValues,
                      );
                      updatedMap[prop.name] = newOpt;
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(
                                propertyValues: updatedMap,
                              ),
                            ),
                          );
                    },
                  ),
                );
              } else {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _InspectorTextField(
                    key: ValueKey('component_prop_${node.id}_${prop.name}'),
                    value: val?.toString() ?? '',
                    label: prop.name,
                    onChanged: (newText) {
                      final updatedMap = Map<String, dynamic>.from(
                        payload.propertyValues,
                      );
                      updatedMap[prop.name] = newText;
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(
                                propertyValues: updatedMap,
                              ),
                            ),
                          );
                    },
                  ),
                );
              }
            }),
          ],

          const SizedBox(height: 8),

          // Instance Actions (Detach / Reset)
          if (!payload.isMaster) ...[
            Divider(color: tokens.panelBorder),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: UiButton(
                    variant: FButtonVariant.outline,
                    prefix: const Icon(Icons.link_off, size: 12),
                    onPressed: () {
                      // Detach instance to normal rectangle / frame
                      final regularPayload = FramePayload(
                        name: payload.componentName,
                        background: payload.backgroundColor,
                        borderColor: payload.borderColor,
                      );
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              type: NodeType.frame,
                              payload: regularPayload,
                            ),
                          );
                    },
                    child: const Text('Detach Instance'),
                  ),
                ),
              ],
            ),
          ],
        ],
      );
    } else if (node.payload is DrawingPayload) {
      final payload = node.payload as DrawingPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RASTER BRUSH & STROKE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          _buildNumberInput('Stroke Width', payload.strokeWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(strokeWidth: val)),
                );
          }),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Smooth Stroke Curves',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              Transform.scale(
                scale: 0.8,
                child: FSwitch(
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
          Row(
            children: [
              Text(
                'ANNOTATION LAYER',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: unresolvedCount > 0 ? tokens.danger : tokens.success,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${payload.pins.length} pins ($unresolvedCount open)',
                  style: TextStyle(
                    color: tokens.handle,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Toggles
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Corner Badge',
                      style: TextStyle(color: tokens.textMuted, fontSize: 11),
                    ),
                    FSwitch(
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
                Divider(color: tokens.panelBorder, height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Leader Tooltips',
                      style: TextStyle(color: tokens.textMuted, fontSize: 11),
                    ),
                    FSwitch(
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
          const SizedBox(height: 14),

          // Pins List
          Text(
            'PINNED NOTES',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),

          if (payload.pins.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No pins yet. Use the Annotate Tool on the toolbar to add a pin.',
                style: TextStyle(color: tokens.textMuted, fontSize: 11),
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
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(4),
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
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pin.text.isNotEmpty
                                ? pin.text
                                : 'Pin #${idx + 1} (No description)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: pin.isResolved
                                  ? tokens.textMuted
                                  : tokens.text,
                              fontSize: 11,
                              decoration: pin.isResolved
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          Text(
                            'By ${pin.author} • ${pin.status.name.toUpperCase()}',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ),
                    UiIconButton(
                      icon: Icons.edit,
                      tooltip: 'Edit Pin',
                      size: FButtonSizeVariant.sm,
                      onPressed: () {
                        showUiDialog(
                          context: context,
                          builder: (ctx) => AnnotationPinEditorDialog(
                            pin: pin,
                            pinIndex: idx,
                            onSave: (updatedPin) {
                              final newPins = List<ImageAnnotationPin>.from(
                                payload.pins,
                              );
                              newPins[idx] = updatedPin;
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(pins: newPins),
                                    ),
                                  );
                            },
                            onDelete: () {
                              final newPins = List<ImageAnnotationPin>.from(
                                payload.pins,
                              )..removeAt(idx);
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(pins: newPins),
                                    ),
                                  );
                            },
                          ),
                        );
                      },
                    ),
                    UiIconButton(
                      icon: Icons.delete_outline,
                      tooltip: 'Delete Pin',
                      variant: FButtonVariant.destructive,
                      size: FButtonSizeVariant.sm,
                      onPressed: () {
                        final newPins = List<ImageAnnotationPin>.from(
                          payload.pins,
                        )..removeAt(idx);
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(pins: newPins),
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
      final payload = node.payload as TablePayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header title & Open Modal Button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'TABLE MATRIX',
                style: TextStyle(
                  color: Color(0xFFA1A1A1),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              UiButton(
                onPressed: () {
                  TableMatrixEditorModal.show(
                    context,
                    node: node,
                    onUpdate: (updated) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(updated);
                    },
                  );
                },
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.open_in_new_rounded, size: 12),
                child: const Text('Open Grid'),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Title Input
          _InspectorTextField(
            value: payload.name,
            label: 'Table Name',
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(name: val)),
                  );
            },
          ),
          const SizedBox(height: 8),

          // Dimensions (Rows / Cols)
          Row(
            children: [
              Expanded(
                child: _buildNumberInput(
                  'Rows',
                  payload.rows.length.toDouble(),
                  (val) {
                    final newRows = List<List<String>>.from(payload.rows);
                    final target = val.toInt().clamp(1, 50);
                    final colCount = payload.columns.isEmpty
                        ? 1
                        : payload.columns.length;
                    while (newRows.length < target) {
                      newRows.add(List.filled(colCount, ''));
                    }
                    if (newRows.length > target) {
                      newRows.removeRange(target, newRows.length);
                    }
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(rows: newRows),
                          ),
                        );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildNumberInput(
                  'Cols',
                  payload.columns.length.toDouble(),
                  (val) {
                    final target = val.toInt().clamp(1, 20);
                    final newCols = List<String>.from(payload.columns);
                    while (newCols.length < target) {
                      newCols.add('Column ${newCols.length + 1}');
                    }
                    if (newCols.length > target) {
                      newCols.removeRange(target, newCols.length);
                    }
                    final newRows = payload.rows.map((r) {
                      final nr = List<String>.from(r);
                      while (nr.length < target) {
                        nr.add('');
                      }
                      if (nr.length > target) {
                        nr.removeRange(target, nr.length);
                      }
                      return nr;
                    }).toList();
                    var newTypes = List<TableCellType>.from(
                      payload.columnTypes,
                    );
                    while (newTypes.length < target) {
                      newTypes.add(TableCellType.text);
                    }
                    if (newTypes.length > target) {
                      newTypes.removeRange(target, newTypes.length);
                    }
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(
                          node.copyWith(
                            payload: payload.copyWith(
                              columns: newCols,
                              rows: newRows,
                              columnTypes: newTypes,
                            ),
                          ),
                        );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Summary Row Switch
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Show Summary Row',
                style: TextStyle(color: Color(0xFFE5E5E5), fontSize: 11),
              ),
              FSwitch(
                value: payload.showSummaryRow,
                onChange: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(showSummaryRow: val),
                        ),
                      );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Column Types Header & Add Button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'COLUMNS & TYPES',
                style: TextStyle(
                  color: Color(0xFFA1A1A1),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              UiButton(
                onPressed: () {
                  final newCols = List<String>.from(payload.columns)
                    ..add('Col ${payload.columns.length + 1}');
                  final newTypes = List<TableCellType>.from(payload.columnTypes)
                    ..add(TableCellType.text);
                  final newRows = payload.rows
                      .map((r) => List<String>.from(r)..add(''))
                      .toList();
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            columns: newCols,
                            columnTypes: newTypes,
                            rows: newRows,
                          ),
                        ),
                      );
                },
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.add, size: 12),
                child: const Text('Add Col'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...payload.columns.asMap().entries.map((entry) {
            final colIndex = entry.key;
            final colName = entry.value;
            final currentType = payload.typeForColumn(colIndex);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  // Rename input
                  Expanded(
                    child: _InspectorTextField(
                      key: ValueKey('col_name_${colIndex}_$colName'),
                      value: colName,
                      onChanged: (val) {
                        final newCols = List<String>.from(payload.columns);
                        newCols[colIndex] = val;
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(columns: newCols),
                              ),
                            );
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Dropdown type
                  Expanded(
                    child: _InspectorSelect<TableCellType>(
                      label: 'Column Type',
                      value: currentType,
                      options: [
                        for (final item in TableCellType.values)
                          (item, item.name.toUpperCase()),
                      ],
                      onChanged: (type) {
                        final newTypes = List<TableCellType>.from(
                          payload.columnTypes,
                        );
                        while (newTypes.length <= colIndex) {
                          newTypes.add(TableCellType.text);
                        }
                        newTypes[colIndex] = type;
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  columnTypes: newTypes,
                                ),
                              ),
                            );
                      },
                    ),
                  ),
                  if (payload.columns.length > 1)
                    UiIconButton(
                      icon: Icons.delete_outline,
                      size: FButtonSizeVariant.sm,
                      variant: FButtonVariant.destructive,
                      tooltip: 'Delete Column',
                      onPressed: () {
                        final newCols = List<String>.from(payload.columns)
                          ..removeAt(colIndex);
                        final newTypes = List<TableCellType>.from(
                          payload.columnTypes,
                        );
                        if (colIndex < newTypes.length) {
                          newTypes.removeAt(colIndex);
                        }
                        final newRows = payload.rows.map((r) {
                          final nr = List<String>.from(r);
                          if (colIndex < nr.length) nr.removeAt(colIndex);
                          return nr;
                        }).toList();
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  columns: newCols,
                                  columnTypes: newTypes,
                                  rows: newRows,
                                ),
                              ),
                            );
                      },
                    ),
                ],
              ),
            );
          }),

          const SizedBox(height: 12),
          Divider(color: tokens.panelBorder),
          const SizedBox(height: 8),

          // Appearance Styling
          const Text(
            'TABLE APPEARANCE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          _buildColorPickerTile(
            context,
            'Header Background',
            payload.headerBgColor,
            (c) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(headerBgColor: c)),
                  );
            },
          ),
          const SizedBox(height: 6),
          _buildColorPickerTile(
            context,
            'Header Text Color',
            payload.headerTextColor,
            (c) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(headerTextColor: c),
                    ),
                  );
            },
          ),
          const SizedBox(height: 6),
          _buildColorPickerTile(
            context,
            'Background Color',
            payload.backgroundColor,
            (c) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(backgroundColor: c),
                    ),
                  );
            },
          ),
          const SizedBox(height: 6),
          _buildColorPickerTile(
            context,
            'Zebra Row Color',
            payload.zebraColor,
            (c) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(zebraColor: c)),
                  );
            },
          ),
          const SizedBox(height: 6),
          _buildColorPickerTile(context, 'Border Color', payload.borderColor, (
            c,
          ) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(borderColor: c)),
                );
          }),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Corner Radius',
                  style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
                ),
              ),
              Text(
                '${payload.cornerRadius.toStringAsFixed(0)}px',
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ],
          ),
          _buildForuiSlider(
            value: payload.cornerRadius,
            min: 0.0,
            max: 20.0,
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
    } else if (node.payload is TodoListPayload) {
      final payload = node.payload as TodoListPayload;
      final completedCount = payload.items.where((i) => i.isDone).length;
      final totalCount = payload.items.length;
      final progress = totalCount > 0 ? (completedCount / totalCount) : 0.0;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header & Quick Actions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'TO-DO LIST',
                  style: TextStyle(
                    color: Color(0xFFA1A1A1),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              UiButton(
                onPressed: () {
                  TodoListEditorModal.show(
                    context,
                    node: node,
                    onUpdate: (updated) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(updated);
                    },
                  );
                },
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.open_in_new_rounded, size: 12),
                child: const Text('Open Modal'),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Title Input
          _InspectorTextField(
            value: payload.title,
            label: 'Checklist Title',
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(title: val)),
                  );
            },
          ),
          const SizedBox(height: 8),

          // Progress Bar Box
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Completed: $completedCount/$totalCount',
                      style: const TextStyle(
                        color: Color(0xFFE5E5E5),
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      '${(progress * 100).toInt()}%',
                      style: TextStyle(
                        color: payload.accentColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FDeterminateProgress(
                  value: progress,
                  semanticsLabel: 'Video generation progress',
                  style: const FDeterminateProgressStyleDelta.delta(
                    constraints: BoxConstraints.tightFor(height: 4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Quick Filter Mode
          Row(
            children: [
              Text(
                'Filter: ',
                style: TextStyle(color: tokens.textMuted, fontSize: 11),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Row(
                  children: [
                    for (final mode in ['all', 'active', 'completed'])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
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
                                  ? FButtonVariant.primary
                                  : FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              child: Text(
                                mode == 'completed'
                                    ? 'DONE'
                                    : mode.toUpperCase(),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Add Task Button
          UiButton(
            prefix: const Icon(Icons.add, size: 14),
            child: const Text('Add Task'),
            onPressed: () {
              final newId = const Uuid().v4();
              final newItems = List<TodoItem>.from(payload.items)
                ..add(TodoItem(id: newId, text: 'New task', isDone: false));
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(items: newItems)),
                  );
            },
          ),
          const SizedBox(height: 8),

          // Task items list
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: payload.items.length,
            onReorderItem: (oldIndex, newIndex) {
              final newItems = List<TodoItem>.from(payload.items);
              final movedItem = newItems.removeAt(oldIndex);
              newItems.insert(newIndex, movedItem);
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(items: newItems)),
                  );
            },
            itemBuilder: (context, index) {
              final item = payload.items[index];
              return Container(
                key: ValueKey(item.id),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: tokens.panelBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Drag handle
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.drag_indicator,
                            size: 14,
                            color: Color(0xFF737373),
                          ),
                        ),
                        // Checkbox toggle
                        Semantics(
                          button: true,
                          checked: item.isDone,
                          label: item.isDone
                              ? 'Mark task active'
                              : 'Mark task done',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              final newItems = List<TodoItem>.from(
                                payload.items,
                              );
                              newItems[index] = item.copyWith(
                                isDone: !item.isDone,
                              );
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        items: newItems,
                                      ),
                                    ),
                                  );
                            },
                            child: Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: item.isDone
                                      ? payload.accentColor
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(3),
                                  border: Border.all(
                                    color: item.isDone
                                        ? payload.accentColor
                                        : const Color(0xFF737373),
                                  ),
                                ),
                                child: item.isDone
                                    ? const Icon(
                                        Icons.check,
                                        size: 12,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Text input inline
                        Expanded(
                          child: _InspectorTextField(
                            key: ValueKey('item_text_${item.id}'),
                            value: item.text,
                            hint: 'Task',
                            onChanged: (val) {
                              final newItems = List<TodoItem>.from(
                                payload.items,
                              );
                              newItems[index] = item.copyWith(text: val);
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        items: newItems,
                                      ),
                                    ),
                                  );
                            },
                          ),
                        ),
                        UiIconButton(
                          icon: Icons.delete_outline,
                          tooltip: 'Delete task',
                          variant: FButtonVariant.destructive,
                          size: FButtonSizeVariant.sm,
                          onPressed: () {
                            final newItems = List<TodoItem>.from(payload.items)
                              ..removeAt(index);
                            ref
                                .read(documentNodesProvider.notifier)
                                .updateNode(
                                  node.copyWith(
                                    payload: payload.copyWith(items: newItems),
                                  ),
                                );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Priority selector & Due date picker
                    Row(
                      children: [
                        // Priority Dropdown
                        Expanded(
                          child: _InspectorSelect<TodoPriority>(
                            label: 'Priority',
                            value: item.priority,
                            options: [
                              for (final option in TodoPriority.values)
                                (option, option.label),
                            ],
                            onChanged: (priority) {
                              final newItems = List<TodoItem>.from(
                                payload.items,
                              );
                              newItems[index] = item.copyWith(
                                priority: priority,
                              );
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        items: newItems,
                                      ),
                                    ),
                                  );
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Due Date Picker Button
                        Expanded(
                          child: UiButton(
                            prefix: const Icon(Icons.calendar_today, size: 12),
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            onPressed: () async {
                              final initial = item.dueDate != null
                                  ? DateTime.tryParse(item.dueDate!) ??
                                        DateTime.now()
                                  : DateTime.now();
                              final picked = await showUiDatePicker(
                                context: context,
                                initialDate: initial,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                final formatted =
                                    '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                final newItems = List<TodoItem>.from(
                                  payload.items,
                                );
                                newItems[index] = item.copyWith(
                                  dueDate: formatted,
                                );
                                ref
                                    .read(documentNodesProvider.notifier)
                                    .updateNode(
                                      node.copyWith(
                                        payload: payload.copyWith(
                                          items: newItems,
                                        ),
                                      ),
                                    );
                              }
                            },
                            child: Flexible(
                              child: Text(
                                item.dueDate?.isNotEmpty == true
                                    ? item.dueDate!
                                    : 'Set Date',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Assignee input
                    _InspectorTextField(
                      key: ValueKey('item_assignee_${item.id}'),
                      value: item.assignee ?? '',
                      label: 'Assignee',
                      onChanged: (val) {
                        final newItems = List<TodoItem>.from(payload.items);
                        newItems[index] = item.copyWith(
                          assignee: val.isEmpty ? null : val,
                        );
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(items: newItems),
                              ),
                            );
                      },
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 12),
          Divider(color: tokens.panelBorder),
          const SizedBox(height: 8),

          // Styling Options
          const Text(
            'CARD APPEARANCE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          _buildColorPickerTile(
            context,
            'Background Color',
            payload.backgroundColor,
            (color) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(backgroundColor: color),
                    ),
                  );
            },
          ),
          const SizedBox(height: 6),
          _buildColorPickerTile(
            context,
            'Accent / Checkbox',
            payload.accentColor,
            (color) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        accentColor: color,
                        borderColor: color,
                      ),
                    ),
                  );
            },
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Border Width',
                  style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
                ),
              ),
              Text(
                '${payload.borderWidth.toStringAsFixed(1)}px',
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ],
          ),
          _buildForuiSlider(
            value: payload.borderWidth,
            min: 0.0,
            max: 6.0,
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(borderWidth: val)),
                  );
            },
          ),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Corner Radius',
                  style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
                ),
              ),
              Text(
                '${payload.cornerRadius.toStringAsFixed(0)}px',
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ],
          ),
          _buildForuiSlider(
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
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              UiButton(
                onPressed: () {
                  ColumnCardEditorModal.show(
                    context,
                    node: node,
                    onUpdate: (updated) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(updated);
                    },
                  );
                },
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.open_in_new_rounded, size: 12),
                child: const Text('Open Modal'),
              ),
            ],
          ),
          const SizedBox(height: 8),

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
          const SizedBox(height: 8),

          // WIP & Stats Box
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(4),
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
                        fontSize: 11,
                        fontWeight: isWipExceeded
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    Text(
                      'Done: $doneCards',
                      style: TextStyle(
                        color: payload.headerColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'WIP Limit: ',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 4),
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
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Collapse: ',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 10,
                          ),
                        ),
                        FSwitch(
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
          const SizedBox(height: 10),

          // Quick Filter Row
          Row(
            children: [
              Text(
                'Filter: ',
                style: TextStyle(color: tokens.textMuted, fontSize: 11),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Row(
                  children: [
                    for (final mode in ['all', 'active', 'done'])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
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
                                  ? FButtonVariant.primary
                                  : FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              child: Text(
                                mode == 'completed'
                                    ? 'DONE'
                                    : mode.toUpperCase(),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Add Card Quick Button
          UiButton(
            prefix: const Icon(Icons.add, size: 14),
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
          const SizedBox(height: 10),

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
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color:
                      card.cardColor?.withValues(alpha: 0.12) ?? tokens.panel,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: card.cardColor ?? tokens.panelBorder,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        FCheckbox(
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
                          icon: Icons.close,
                          tooltip: 'Delete card',
                          variant: FButtonVariant.destructive,
                          size: FButtonSizeVariant.sm,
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
                              (ColumnCardPriority.none, '⚪ None'),
                              (ColumnCardPriority.low, '🔵 Low'),
                              (ColumnCardPriority.medium, '🟡 Med'),
                              (ColumnCardPriority.high, '🔴 High'),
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
                        const SizedBox(width: 4),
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

          const SizedBox(height: 12),
          Divider(color: tokens.panelBorder),
          const SizedBox(height: 8),

          // Styling Options
          const Text(
            'COLUMN APPEARANCE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),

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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),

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
          const SizedBox(height: 8),

          const Text(
            'Corner Radius',
            style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
          ),
          _buildForuiSlider(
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
      final payload = node.payload as NestedBoardPayload;
      final count = payload.subNodes.isNotEmpty
          ? payload.subNodes.length
          : payload.childNodeCount;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'NESTED BOARD',
                style: TextStyle(
                  color: Color(0xFFA1A1A1),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              UiButton(
                onPressed: () {
                  NestedBoardScreen.show(
                    context,
                    node: node,
                    onUpdate: (updated) {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(updated);
                    },
                  );
                },
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.open_in_new_rounded, size: 12),
                child: const Text('Open Sub-Canvas'),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Open Full Sub-Canvas Action Button
          SizedBox(
            width: double.infinity,
            child: UiButton(
              onPressed: () {
                NestedBoardScreen.show(
                  context,
                  node: node,
                  onUpdate: (updated) {
                    ref
                        .read(documentNodesProvider.notifier)
                        .updateNode(updated);
                  },
                );
              },
              prefix: const Icon(Icons.dashboard_customize_outlined, size: 14),
              child: const Text('Open Sub-Canvas Workspace'),
            ),
          ),
          const SizedBox(height: 12),

          // Board Title Input
          _InspectorTextField(
            value: payload.boardName,
            label: 'Board Name',
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      name: val.trim().isEmpty ? 'Nested Board' : val.trim(),
                      payload: payload.copyWith(boardName: val),
                    ),
                  );
            },
          ),
          const SizedBox(height: 8),

          // Board Description Input
          _InspectorTextField(
            value: payload.description,
            label: 'Description',
            minLines: 2,
            maxLines: 2,
            onChanged: (val) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: payload.copyWith(description: val)),
                  );
            },
          ),
          const SizedBox(height: 10),

          // Items summary card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.layers_outlined, size: 14, color: tokens.accent),
                const SizedBox(width: 6),
                Text(
                  'Contains $count canvas items',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Divider(color: tokens.panelBorder),
          const SizedBox(height: 8),

          // Board Appearance
          const Text(
            'BOARD APPEARANCE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),

          _buildColorPickerTile(
            context,
            'Accent / Title Color',
            payload.accentColor,
            (newColor) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(accentColor: newColor),
                    ),
                  );
            },
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Show Grid Preview',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              FSwitch(
                value: payload.showGridPreview,
                onChange: (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(showGridPreview: val),
                        ),
                      );
                },
              ),
            ],
          ),
          const SizedBox(height: 4),

          _buildNumberInput('Border Width', payload.borderWidth, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(borderWidth: val.clamp(0.0, 8.0)),
                  ),
                );
          }),
        ],
      );
    } else if (node.payload is VideoPayload) {
      final payload = node.payload as VideoPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'VIDEO CARD',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          _InspectorTextField(
            value: payload.caption ?? '',
            label: 'Description',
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
          const SizedBox(height: 8),
          _InspectorTextField(
            value: payload.videoUrl ?? payload.videoPath ?? '',
            label: 'Video URL or Path',
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        videoUrl: v.startsWith('http') ? v : null,
                        videoPath: v.startsWith('http') ? null : v,
                        isTemporary: false,
                      ),
                    ),
                  );
            },
          ),
          const SizedBox(height: 6),
          UiButton(
            variant: FButtonVariant.outline,
            prefix: const Icon(Icons.folder_open, size: 16),
            onPressed: () async {
              final result = await AssetService().pickVideo();
              if (result == null) return;

              VideoArtifact? artifact;
              final bytes = result.bytes;
              if (bytes != null && bytes.isNotEmpty) {
                try {
                  artifact = await createVideoArtifactStore().save(
                    bytes,
                    fileName: result.name,
                  );
                } catch (error) {
                  if (!context.mounted) return;
                  showUiToast(
                    context,
                    'Video could not be stored: $error',
                    variant: UiToastVariant.error,
                  );
                  return;
                }
              }
              if (!context.mounted) return;

              final path =
                  artifact?.path ??
                  (result.path?.trim().isNotEmpty == true ? result.path : null);
              final url =
                  artifact?.url ??
                  (result.remoteUrl?.trim().isNotEmpty == true
                      ? result.remoteUrl
                      : null);
              if (path == null && url == null) {
                showUiToast(
                  context,
                  'The selected video could not be stored.',
                  variant: UiToastVariant.error,
                );
                return;
              }
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        title: result.name,
                        videoPath: path,
                        videoUrl: url,
                        videoArtifactReference: artifact?.reference,
                        sourceError: '',
                        isTemporary: false,
                      ),
                    ),
                  );
            },
            child: const Text('Choose video file'),
          ),
        ],
      );
    } else if (node.payload is AudioPayload) {
      final payload = node.payload as AudioPayload;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'AUDIO CARD',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          _InspectorTextField(
            value: payload.audioUrl ?? payload.audioPath ?? '',
            label: 'Audio URL / File Path',
            onChanged: (v) {
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        audioUrl: AudioPayload.isRemoteSource(v) ? v : null,
                        audioPath: AudioPayload.isRemoteSource(v) ? null : v,
                      ),
                    ),
                  );
            },
          ),
          const SizedBox(height: 6),
          UiButton(
            variant: FButtonVariant.outline,
            prefix: const Icon(Icons.folder_open, size: 16),
            onPressed: () async {
              final result = await AssetService().pickAudio();
              if (result == null) return;
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        trackName: result.name,
                        audioPath: result.path,
                        audioUrl: result.remoteUrl,
                      ),
                    ),
                  );
            },
            child: const Text('Choose audio file'),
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
          const Text(
            'MAP LOCATION',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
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
              const SizedBox(width: 8),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  variant: FButtonVariant.outline,
                  prefix: const Icon(Icons.my_location, size: 15),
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
              const SizedBox(width: 8),
              Expanded(
                child: UiButton(
                  prefix: const Icon(Icons.map_outlined, size: 15),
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
          const Text(
            'EMBED MEDIA',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          _InspectorTextField(
            value: payload.title ?? '',
            label: 'Title',
            onChanged: (value) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(title: value)),
                ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          _InspectorTextField(
            value: payload.thumbnailUrl ?? '',
            label: 'Thumbnail URL',
            onChanged: (value) => ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: payload.copyWith(thumbnailUrl: value)),
                ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  prefix: const Icon(Icons.play_arrow, size: 15),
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
              const SizedBox(width: 8),
              Expanded(
                child: UiButton(
                  prefix: const Icon(Icons.open_in_new, size: 15),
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
          const Text(
            'DOCUMENT CARD',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          // Action Button: Open Document Editor
          SizedBox(
            width: double.infinity,
            child: UiButton(
              prefix: const Icon(Icons.edit_note_outlined, size: 16),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => DocumentEditorScreen(
                      initialPayload: payload,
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
          Divider(color: tokens.panelBorder, height: 24),
          const Text(
            'PAGE & TEMPLATE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 10),
          // Orientation Switch
          Row(
            children: [
              Expanded(
                child: UiButton(
                  variant: !payload.isLandscape
                      ? FButtonVariant.primary
                      : FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  prefix: const Icon(Icons.crop_portrait, size: 14),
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
              const SizedBox(width: 8),
              Expanded(
                child: UiButton(
                  variant: payload.isLandscape
                      ? FButtonVariant.primary
                      : FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  prefix: const Icon(Icons.crop_landscape, size: 14),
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
          Divider(color: tokens.panelBorder, height: 24),
          const Text(
            'CARD APPEARANCE',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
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
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.braunOrange
                            : theme.borderColor,
                        width: isSelected ? 2.0 : 1.0,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        theme.name.split(' ').first,
                        style: TextStyle(
                          fontSize: 9,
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
          const SizedBox(height: 14),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 10),
          // Border Width & Corner Radius
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Border: ${payload.borderWidth.toStringAsFixed(1)}px',
                      style: const TextStyle(
                        color: Color(0xFFA1A1A1),
                        fontSize: 10,
                      ),
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                      ),
                      child: _buildForuiSlider(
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
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Radius: ${payload.cornerRadius.round()}px',
                      style: const TextStyle(
                        color: Color(0xFFA1A1A1),
                        fontSize: 10,
                      ),
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                      ),
                      child: _buildForuiSlider(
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
          const SizedBox(height: 6),
          // Toggle: Drop Shadow
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Drop Shadow',
                style: TextStyle(color: Colors.white, fontSize: 11),
              ),
              FSwitch(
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
          const Text(
            'GROUP CONTAINER',
            style: TextStyle(
              color: Color(0xFFA1A1A1),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Contains ${payload.childNodeIds.length} elements',
            style: const TextStyle(color: Color(0xFFE5E5E5), fontSize: 12),
          ),
          const SizedBox(height: 12),
          UiButton(
            onPressed: () {
              ref.read(documentNodesProvider.notifier).ungroupNodes(node.id);
              ref
                  .read(selectionProvider.notifier)
                  .selectAll(payload.childNodeIds);
            },
            variant: FButtonVariant.outline,
            prefix: const Icon(Icons.folder_open, size: 14),
            child: const Text('Ungroup (Ctrl+Shift+G)'),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildForuiSlider({
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    final range = max - min;
    final normalized = range <= 0
        ? 0.0
        : ((value - min) / range).clamp(0.0, 1.0);
    return FSlider(
      control: FSliderControl.managedContinuous(
        initial: FSliderValue(max: normalized),
        onChange: (next) => onChanged(min + next.max * range),
      ),
      tooltipControls: const FSliderTooltipControls.disabled(),
    );
  }

  Widget _buildTypographyControls(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    TextPayload payload,
  ) {
    const fonts = [
      'Inter',
      'Roboto',
      'Poppins',
      'Fira Code',
      'Caveat',
      'Playfair Display',
    ];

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
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildNumberInput('Size', payload.fontSize, (value) {
                updatePayload(
                  payload.copyWith(fontSize: value.clamp(6.0, 200.0)),
                );
              }),
            ),
            const SizedBox(width: 8),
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
        const SizedBox(height: 8),
        _buildColorPickerTile(context, 'Text Color', payload.color, (color) {
          updatePayload(payload.copyWith(color: color));
        }),
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
        select<TextSizeMode>(
          label: 'Sizing',
          value: payload.sizeMode,
          options: [for (final mode in TextSizeMode.values) (mode, mode.name)],
          onChanged: (mode) {
            if (mode != null) updatePayload(payload.copyWith(sizeMode: mode));
          },
        ),
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
        _buildNumberInput('Line Height', payload.lineHeight, (value) {
          updatePayload(payload.copyWith(lineHeight: value.clamp(0.5, 4.0)));
        }),
        const SizedBox(height: 8),
        _buildNumberInput('Letter Space', payload.letterSpacing, (value) {
          updatePayload(
            payload.copyWith(letterSpacing: value.clamp(-5.0, 20.0)),
          );
        }),
        const SizedBox(height: 8),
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
            const SizedBox(width: 8),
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
        const SizedBox(height: 8),
        _buildColorPickerTile(
          context,
          'Outline Color',
          payload.strokeColor ?? payload.color,
          (color) => updatePayload(payload.copyWith(strokeColor: color)),
        ),
        const SizedBox(height: 8),
        _buildColorPickerTile(
          context,
          'Shadow Color',
          payload.shadowColor ?? Colors.black,
          (color) => updatePayload(payload.copyWith(shadowColor: color)),
        ),
        const SizedBox(height: 8),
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
            const SizedBox(width: 8),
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
        const SizedBox(height: 8),
        _buildColorPickerTile(
          context,
          'Background Badge',
          payload.backgroundColor ?? Colors.transparent,
          (color) => updatePayload(payload.copyWith(backgroundColor: color)),
        ),
        if (payload.renderMode == TextRenderMode.rich) ...[
          const SizedBox(height: 12),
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
        const SizedBox(height: 8),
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
    final tokens = context.theme.appTokens;
    final blocks = payload.blocks ?? const <RichTextBlock>[];

    void update(List<RichTextBlock> newBlocks) {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            node.copyWith(payload: payload.copyWith(blocks: newBlocks)),
          );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: tokens.panelBorder),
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
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              UiIconButton(
                icon: Icons.delete_outline,
                size: FButtonSizeVariant.sm,
                variant: FButtonVariant.destructive,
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
              final span = RichTextSpan(text: val);
              final newBlocks = List<RichTextBlock>.from(blocks);
              newBlocks[index] = block.copyWith(spans: [span]);
              update(newBlocks);
            },
          ),
          const SizedBox(height: 4),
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
              _buildStyleToggle('🔗', _spanLink(block) != null, () {
                _promptLink(context, block, index, blocks, update);
              }),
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
      builder: (dialogContext) => FDialog(
        semanticsLabel: 'Add hyperlink',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add Hyperlink', style: style.titleTextStyle),
              const SizedBox(height: 12),
              UiTextField(
                controller: controller,
                autofocus: true,
                hint: 'https://...',
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () {
                      final url = controller.text.trim();
                      final spans = block.spans.isEmpty
                          ? [const RichTextSpan(text: '')]
                          : block.spans;
                      final newBlocks = List<RichTextBlock>.from(blocks);
                      newBlocks[index] = block.copyWith(
                        spans: spans
                            .map(
                              (s) =>
                                  s.copyWith(linkUrl: url.isEmpty ? null : url),
                            )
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

  Widget _buildStyleToggle(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: UiButton(
        onPressed: onTap,
        semanticsLabel: 'Toggle $label formatting',
        variant: active ? FButtonVariant.primary : FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            decoration: label == 'U' ? TextDecoration.underline : null,
            decorationThickness: 2,
          ),
        ),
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
      builder: (dialogContext) => FDialog(
        semanticsLabel: 'Object history',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(20),
          child: SizedBox(
            width: 320,
            height: 360,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('OBJECT HISTORY', style: style.titleTextStyle),
                const SizedBox(height: 12),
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
                              variant: FButtonVariant.outline,
                              prefix: const Icon(Icons.restore, size: 16),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_formatTime(entry.timestamp)),
                                    Text(
                                      entry.snapshot.type.name.toUpperCase(),
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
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

  Future<void> _replaceImage(
    BuildContext context,
    WidgetRef ref,
    CanvasNode node,
    ImagePayload payload,
  ) async {
    final sync = ref.read(supabaseSyncServiceProvider);
    final picker = AssetService(sync);
    final result = await picker.pickImage();
    if (result == null) return;
    if (result.bytes != null && result.bytes!.isNotEmpty) {
      final key = result.path ?? result.previewUrl ?? result.name;
      final img = await CanvasImageCache.instance.decodeAndCacheBytes(
        key,
        result.bytes!,
      );
      if (img != null) {
        if (result.path != null) {
          CanvasImageCache.instance.cacheImage(result.path!, img);
        }
        if (result.previewUrl != null) {
          CanvasImageCache.instance.cacheImage(result.previewUrl!, img);
        }
      }
    }
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          node.copyWith(
            payload: payload.copyWith(
              localPath: result.path,
              url: result.previewUrl ?? payload.url,
              assetId: result.name,
              caption: payload.caption,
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
    final tokens = context.theme.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Image Header & Source
        Row(
          children: [
            const Text(
              'IMAGE ASSET',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF525252).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF525252)),
              ),
              child: Text(
                payload.url != null
                    ? 'CLOUD / BASE64'
                    : (payload.localPath != null ? 'LOCAL FILE' : 'EMPTY'),
                style: const TextStyle(
                  color: Color(0xFFBDBDBD),
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          payload.assetId ??
              payload.localPath ??
              (payload.url != null ? 'Data URI Image' : 'No image loaded'),
          style: const TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 10),

        // Action Buttons Row: Replace & Crop
        Row(
          children: [
            Expanded(
              child: UiButton(
                variant: FButtonVariant.outline,
                prefix: const Icon(Icons.file_upload_outlined, size: 14),
                onPressed: () => _replaceImage(context, ref, node, payload),
                child: const Text('Replace'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: UiButton(
                variant: FButtonVariant.outline,
                prefix: const Icon(Icons.crop, size: 14),
                onPressed: () =>
                    _openImageCropDialog(context, ref, node, payload),
                child: const Text('Crop'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Transform Buttons: Rotate 90, Flip H, Flip V
        Row(
          children: [
            Expanded(
              child: UiButton(
                variant: FButtonVariant.outline,
                prefix: const Icon(Icons.rotate_right, size: 14),
                onPressed: () {
                  final newRotation =
                      (node.rotation + (math.pi / 2)) % (2 * math.pi);
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(node.copyWith(rotation: newRotation));
                },
                child: const Text('Rotate'),
              ),
            ),
            const SizedBox(width: 6),
            UiButton(
              variant: payload.flipHorizontal
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              prefix: const Icon(Icons.flip, size: 16),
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
            const SizedBox(width: 6),
            UiButton(
              variant: payload.flipVertical
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              prefix: Transform.rotate(
                angle: math.pi / 2,
                child: const Icon(Icons.flip, size: 16),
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

        Divider(color: tokens.panelBorder, height: 24),

        // BoxFit Fitting Modes
        const Text(
          'IMAGE FIT MODE',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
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
                    ? FButtonVariant.primary
                    : FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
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
                  style: const TextStyle(fontSize: 11),
                ),
              ),
          ],
        ),

        Divider(color: tokens.panelBorder, height: 24),

        // Corner Radius Section
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'CORNER RADIUS',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            UiIconButton(
              icon: payload.independentCorners
                  ? Icons.rounded_corner
                  : Icons.all_out,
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
        const SizedBox(height: 6),
        if (!payload.independentCorners) ...[
          _buildForuiSlider(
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
              const SizedBox(width: 6),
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
              const SizedBox(width: 6),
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
              const SizedBox(width: 6),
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

        Divider(color: tokens.panelBorder, height: 24),

        // Border & Stroke
        const Text(
          'BORDER & STROKE',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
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
            const SizedBox(width: 10),
            Expanded(
              child: _buildForuiSlider(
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
              style: const TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
            ),
          ],
        ),

        Divider(color: tokens.panelBorder, height: 24),

        // Color Filter Adjustments
        const Text(
          'IMAGE FILTERS & PRESETS',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            UiButton(
              variant: !payload.grayscale && !payload.sepia && !payload.invert
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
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
              child: const Text('Normal', style: TextStyle(fontSize: 11)),
            ),
            UiButton(
              variant: payload.grayscale
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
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
              child: const Text('Grayscale', style: TextStyle(fontSize: 11)),
            ),
            UiButton(
              variant: payload.sepia
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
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
              child: const Text('Sepia', style: TextStyle(fontSize: 11)),
            ),
            UiButton(
              variant: payload.invert
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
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
              child: const Text('Invert', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Brightness
        Row(
          children: [
            const SizedBox(
              width: 65,
              child: Text(
                'Brightness',
                style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
              ),
            ),
            Expanded(
              child: _buildForuiSlider(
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
              style: const TextStyle(color: Color(0xFFA1A1A1), fontSize: 10),
            ),
          ],
        ),

        // Contrast
        Row(
          children: [
            const SizedBox(
              width: 65,
              child: Text(
                'Contrast',
                style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
              ),
            ),
            Expanded(
              child: _buildForuiSlider(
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
              style: const TextStyle(color: Color(0xFFA1A1A1), fontSize: 10),
            ),
          ],
        ),

        // Blur
        Row(
          children: [
            const SizedBox(
              width: 65,
              child: Text(
                'Blur',
                style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
              ),
            ),
            Expanded(
              child: _buildForuiSlider(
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
              style: const TextStyle(color: Color(0xFFA1A1A1), fontSize: 10),
            ),
          ],
        ),

        Divider(color: tokens.panelBorder, height: 24),

        // Drop Shadow
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'DROP SHADOW',
              style: TextStyle(
                color: Color(0xFFA1A1A1),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            FSwitch(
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
              const SizedBox(width: 8),
              Expanded(
                child: _buildForuiSlider(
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
                style: const TextStyle(color: Color(0xFFA1A1A1), fontSize: 10),
              ),
            ],
          ),
        ],

        Divider(color: tokens.panelBorder, height: 24),

        // Caption Input
        const Text(
          'CAPTION OVERLAY',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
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
    Uint8List? bytes;

    if (payload.url != null && payload.url!.startsWith('data:image')) {
      final base64Content = payload.url!.split(',').last;
      bytes = base64Decode(base64Content);
    } else if (payload.localPath != null && !kIsWeb) {
      final f = File(payload.localPath!);
      if (await f.exists()) {
        bytes = await f.readAsBytes();
      }
    }

    if (!context.mounted) return;
    if (bytes == null) {
      showUiToast(
        context,
        'No local or base64 image data available to crop.',
        variant: UiToastVariant.error,
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => ImageCropScreen(
          imageData: bytes!,
          onCropped: (croppedBytes) {
            final base64Str = base64Encode(croppedBytes);
            final previewUrl = 'data:image/png;base64,$base64Str';
            String? newLocalPath;
            if (!kIsWeb) {
              final dir = Directory.systemTemp;
              final file = File(
                '${dir.path}/cropped_${DateTime.now().millisecondsSinceEpoch}.png',
              );
              file.writeAsBytesSync(croppedBytes);
              newLocalPath = file.path;
            }
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      localPath: newLocalPath,
                      url: previewUrl,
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
    final tokens = context.theme.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'FILE ATTACHMENT',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),

        // File Details Card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: tokens.panelBorder),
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
                      borderRadius: BorderRadius.circular(4),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      payload.fileExtension.toUpperCase().replaceAll('.', ''),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          payload.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${payload.fileSizeText} • ${payload.fileExtension.toUpperCase()}',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Action Buttons: Open & Replace
              Row(
                children: [
                  Expanded(
                    child: UiButton(
                      prefix: const Icon(Icons.open_in_new, size: 14),
                      onPressed: () => openFilePreview(
                        context,
                        payload,
                        onAnnotationsChanged: (annotations) {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  payload: payload.copyWith(
                                    pdfAnnotations: annotations,
                                  ),
                                ),
                              );
                        },
                      ),
                      child: const Text('Open / Preview'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    variant: FButtonVariant.outline,
                    prefix: const Icon(Icons.swap_horiz, size: 14),
                    onPressed: () async {
                      final sync = ref.read(supabaseSyncServiceProvider);
                      final picker = AssetService(sync);
                      final result = await picker.pickAnyFile();
                      if (result != null) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: payload.copyWith(
                                  fileName: result.name,
                                  fileExtension: result.fileExt,
                                  fileSizeText: result.formattedSize,
                                  localPath: result.path,
                                  base64Data: result.bytes != null
                                      ? base64Encode(result.bytes!)
                                      : null,
                                  remoteUrl: result.remoteUrl,
                                  clearPdfAnnotations: true,
                                ),
                              ),
                            );
                      }
                    },
                    child: const Text('Replace'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Metadata Fields
        const Text(
          'LABELS & TEXT',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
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
        const SizedBox(height: 16),

        // Styling Section
        const Text(
          'CARD STYLING',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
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
        const SizedBox(height: 6),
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
        const SizedBox(height: 6),
        _buildColorPickerTile(context, 'Border Color', payload.borderColor, (
          c,
        ) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(payload: payload.copyWith(borderColor: c)),
              );
        }),
        const SizedBox(height: 12),

        // Border Width & Corner Radius
        Row(
          children: [
            const Text(
              'Border Width',
              style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
            ),
            const Spacer(),
            Text(
              '${payload.borderWidth.toStringAsFixed(1)}px',
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ],
        ),
        _buildForuiSlider(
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
        const SizedBox(height: 6),
        Row(
          children: [
            const Text(
              'Corner Radius',
              style: TextStyle(color: Color(0xFFA1A1A1), fontSize: 11),
            ),
            const Spacer(),
            Text(
              '${payload.cornerRadius.toInt()}px',
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ],
        ),
        _buildForuiSlider(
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
        const SizedBox(height: 12),

        // Shadow Toggle
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: tokens.panelBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Drop Shadow',
                style: TextStyle(color: Color(0xFFE5E5E5), fontSize: 11),
              ),
              FSwitch(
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
    final tokens = context.theme.appTokens;
    final activePreset = FramePresetsCatalog.findById(payload.presetId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Presets & Orientation Header
        const Text(
          'FRAME PRESET & SIZE',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: UiButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  prefix: const Icon(Icons.devices_outlined, size: 14),
                  onPressed: () {
                    showUiDialog(
                      context: context,
                      builder: (ctx) => FramePresetDialog(
                        currentPreset: activePreset,
                        isLandscape: payload.isLandscape,
                        onSelectPreset: (preset, isLandscape) {
                          final newW = preset.getWidth(isLandscape);
                          final newH = preset.getHeight(isLandscape);
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  width: newW,
                                  height: newH,
                                  payload: payload.copyWith(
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
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            UiIconButton(
              icon: payload.isLandscape
                  ? Icons.stay_current_landscape
                  : Icons.stay_current_portrait,
              tooltip:
                  'Swap Orientation (${payload.isLandscape ? "Landscape" : "Portrait"})',
              onPressed: () {
                final newLandscape = !payload.isLandscape;
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        width: node.height,
                        height: node.width,
                        payload: payload.copyWith(isLandscape: newLandscape),
                      ),
                    );
              },
            ),
          ],
        ),
        Divider(color: tokens.panelBorder, height: 20),

        // Surface & Clip Styling
        const Text(
          'SURFACE & APPEARANCE',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        _buildColorPickerTile(context, 'Background Fill', payload.background, (
          newColor,
        ) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(payload: payload.copyWith(background: newColor)),
              );
        }),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _buildColorPickerTile(
                context,
                'Gradient End',
                payload.backgroundGradientEnd ?? payload.background,
                (newColor) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            backgroundGradientEnd: newColor,
                          ),
                        ),
                      );
                },
              ),
            ),
            if (payload.backgroundGradientEnd != null)
              UiIconButton(
                icon: Icons.clear,
                tooltip: 'Remove Gradient',
                variant: FButtonVariant.destructive,
                size: FButtonSizeVariant.sm,
                onPressed: () {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(clearGradient: true),
                        ),
                      );
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        _buildNumberInput('Corner Radius', payload.cornerRadius, (val) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(
                  payload: payload.copyWith(
                    cornerRadius: val.clamp(0.0, 500.0),
                  ),
                ),
              );
        }),
        const SizedBox(height: 8),
        _buildColorPickerTile(context, 'Border Color', payload.borderColor, (
          newColor,
        ) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(payload: payload.copyWith(borderColor: newColor)),
              );
        }),
        const SizedBox(height: 8),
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
            const SizedBox(width: 8),
            UiButton(
              variant: payload.isDashedBorder
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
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
              child: const Text('Dashed', style: TextStyle(fontSize: 10)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              FCheckbox(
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
              const SizedBox(width: 8),
              const Text(
                'Clip Content',
                style: TextStyle(color: Color(0xFFF5F5F5), fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              FCheckbox(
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
              const SizedBox(width: 8),
              const Text(
                'Drop Shadow',
                style: TextStyle(color: Color(0xFFF5F5F5), fontSize: 12),
              ),
            ],
          ),
        ),
        Divider(color: tokens.panelBorder, height: 20),

        // Auto-Layout Section
        const Text(
          'AUTO-LAYOUT ENGINE',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final option in const [
              (AutoLayoutDirection.none, 'Off', Icons.close),
              (
                AutoLayoutDirection.horizontal,
                'Row',
                Icons.view_column_outlined,
              ),
              (AutoLayoutDirection.vertical, 'Col', Icons.table_rows_outlined),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: UiButton(
                    variant: payload.layoutDirection == option.$1
                        ? FButtonVariant.primary
                        : FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPressed: () {
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateNode(
                            node.copyWith(
                              payload: payload.copyWith(
                                layoutDirection: option.$1,
                              ),
                            ),
                          );
                      ref
                          .read(documentNodesProvider.notifier)
                          .applyAutoLayoutToFrame(node.id);
                    },
                    prefix: Icon(option.$3, size: 14),
                    child: Text(option.$2),
                  ),
                ),
              ),
          ],
        ),
        if (payload.layoutDirection != AutoLayoutDirection.none) ...[
          const SizedBox(height: 8),
          _buildNumberInput('Item Spacing (Gap)', payload.itemSpacing, (val) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      itemSpacing: val.clamp(0.0, 200.0),
                    ),
                  ),
                );
            ref
                .read(documentNodesProvider.notifier)
                .applyAutoLayoutToFrame(node.id);
          }),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildNumberInput('Pad X', payload.paddingLeft, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            paddingLeft: val.clamp(0.0, 200.0),
                            paddingRight: val.clamp(0.0, 200.0),
                          ),
                        ),
                      );
                  ref
                      .read(documentNodesProvider.notifier)
                      .applyAutoLayoutToFrame(node.id);
                }),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildNumberInput('Pad Y', payload.paddingTop, (val) {
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          payload: payload.copyWith(
                            paddingTop: val.clamp(0.0, 200.0),
                            paddingBottom: val.clamp(0.0, 200.0),
                          ),
                        ),
                      );
                  ref
                      .read(documentNodesProvider.notifier)
                      .applyAutoLayoutToFrame(node.id);
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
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
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(layoutAlign: align),
                    ),
                  );
              ref
                  .read(documentNodesProvider.notifier)
                  .applyAutoLayoutToFrame(node.id);
            },
          ),
        ],
        Divider(color: tokens.panelBorder, height: 20),

        // Quick Export Section
        const Text(
          'QUICK FRAME EXPORT',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: UiButton(
                variant: FButtonVariant.outline,
                prefix: const Icon(Icons.image_outlined, size: 14),
                onPressed: () => _exportSingleFrame(context, ref, node, 'png'),
                child: const Text('PNG'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: UiButton(
                variant: FButtonVariant.outline,
                prefix: const Icon(Icons.code, size: 14),
                onPressed: () => _exportSingleFrame(context, ref, node, 'svg'),
                child: const Text('SVG'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: UiButton(
                variant: FButtonVariant.outline,
                prefix: const Icon(Icons.picture_as_pdf_outlined, size: 14),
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
  }) => _ColorPickerDialog(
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
    final tokens = context.theme.appTokens;
    return Semantics(
      button: true,
      label: 'Pick color',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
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
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: tokens.panelBorder, width: 1.2),
          ),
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
    final tokens = context.theme.appTokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFFE5E5E5), fontSize: 12),
        ),
        Semantics(
          button: true,
          label: 'Pick $label',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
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
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: tokens.panelBorder, width: 1.2),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConnectorHeader(
    BuildContext context,
    WidgetRef ref,
    CanvasEdge edge,
  ) {
    final tokens = context.theme.appTokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(Icons.hub_outlined, color: tokens.accent, size: 16),
            const SizedBox(width: 6),
            Text(
              'SMART CONNECTOR',
              style: TextStyle(
                color: tokens.accent,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        UiIconButton(
          icon: Icons.delete_outline,
          variant: FButtonVariant.destructive,
          size: FButtonSizeVariant.sm,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ROUTING & ANCHORS',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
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
        const SizedBox(height: 8),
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
            const SizedBox(width: 8),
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
        const SizedBox(height: 16),
        const Text(
          'ENDPOINTS & CAPS',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        _InspectorSelect<LineMarker>(
          label: 'Start Marker',
          value: edge.startMarker,
          options: const [
            (LineMarker.none, 'None ───'),
            (LineMarker.arrow, 'Arrow 🡐'),
            (LineMarker.circle, 'Circle ●'),
            (LineMarker.diamond, 'Diamond ◆'),
          ],
          onChanged: (marker) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(startMarker: marker));
          },
        ),
        const SizedBox(height: 8),
        _InspectorSelect<LineMarker>(
          label: 'End Marker',
          value: edge.endMarker,
          options: const [
            (LineMarker.none, 'None ───'),
            (LineMarker.arrow, 'Arrow 🡒'),
            (LineMarker.circle, 'Circle ●'),
            (LineMarker.diamond, 'Diamond ◆'),
          ],
          onChanged: (marker) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(endMarker: marker));
          },
        ),
        const SizedBox(height: 16),
        const Text(
          'STROKE & STYLING',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        _buildColorPickerTile(context, 'Line Color', edge.strokeColor, (c) {
          ref
              .read(documentEdgesProvider.notifier)
              .updateEdge(edge.copyWith(strokeColor: c));
        }),
        const SizedBox(height: 8),
        _buildNumberInput('Stroke Width', edge.strokeWidth, (val) {
          ref
              .read(documentEdgesProvider.notifier)
              .updateEdge(edge.copyWith(strokeWidth: val.clamp(0.5, 30.0)));
        }),
        const SizedBox(height: 8),
        _InspectorSelect<StrokeStyle>(
          label: 'Stroke Style',
          value: edge.strokeStyle,
          options: const [
            (StrokeStyle.solid, 'Solid ───'),
            (StrokeStyle.dashed, 'Dashed ╌╌╌'),
            (StrokeStyle.dotted, 'Dotted ···'),
          ],
          onChanged: (style) {
            ref
                .read(documentEdgesProvider.notifier)
                .updateEdge(edge.copyWith(strokeStyle: style));
          },
        ),
        const SizedBox(height: 16),
        const Text(
          'LABEL & BADGE',
          style: TextStyle(
            color: Color(0xFFA1A1A1),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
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
