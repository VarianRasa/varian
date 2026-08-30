import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import '../../../../domain/models/node_payload.dart';

class AnnotationPinEditorDialog extends StatefulWidget {
  final ImageAnnotationPin pin;
  final int pinIndex;
  final ValueChanged<ImageAnnotationPin> onSave;
  final VoidCallback onDelete;

  const AnnotationPinEditorDialog({
    super.key,
    required this.pin,
    required this.pinIndex,
    required this.onSave,
    required this.onDelete,
  });

  @override
  State<AnnotationPinEditorDialog> createState() =>
      _AnnotationPinEditorDialogState();
}

class _AnnotationPinEditorDialogState extends State<AnnotationPinEditorDialog> {
  late TextEditingController _textController;
  late TextEditingController _authorController;
  late AnnotationPinStatus _status;
  late Color _color;
  late bool _isResolved;

  static const List<Color> _presetColors = [
    Color(0xFFEC4899), // Pink
    Color(0xFFEF4444), // Red
    Color(0xFFF59E0B), // Amber
    Color(0xFF10B981), // Emerald
    Color(0xFF3B82F6), // Blue
    Color(0xFF8B5CF6), // Purple
  ];

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.pin.text);
    _authorController = TextEditingController(text: widget.pin.author);
    _status = widget.pin.status;
    _color = widget.pin.color;
    _isResolved = widget.pin.isResolved;
  }

  @override
  void dispose() {
    _textController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  void _submit() {
    final updated = widget.pin.copyWith(
      text: _textController.text.trim(),
      author: _authorController.text.trim().isEmpty
          ? 'Anonymous'
          : _authorController.text.trim(),
      status: _status,
      color: _color,
      isResolved: _isResolved,
      createdAt: widget.pin.createdAt ?? DateTime.now(),
    );
    widget.onSave(updated);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final timeFormatted = widget.pin.createdAt != null
        ? '${widget.pin.createdAt!.day.toString().padLeft(2, '0')}/${widget.pin.createdAt!.month.toString().padLeft(2, '0')}/${widget.pin.createdAt!.year} ${widget.pin.createdAt!.hour.toString().padLeft(2, '0')}:${widget.pin.createdAt!.minute.toString().padLeft(2, '0')}'
        : 'Just now';

    return FDialog(
      builder: (context, style) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 440,
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.panelRadius),
                border: Border.all(color: tokens.panelBorder, width: 1.2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: tokens.panelBorder),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: _isResolved ? tokens.success : _color,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _isResolved ? '✓' : '${widget.pinIndex + 1}',
                            style: TextStyle(
                              color: tokens.handle,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Annotation Pin #${widget.pinIndex + 1}',
                            style: TextStyle(
                              color: tokens.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        UiIconButton(
                          icon: Icons.close,
                          tooltip: 'Close',
                          size: FButtonSizeVariant.sm,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),

                  // Body
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Comment / Note',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        UiTextField(
                          controller: _textController,
                          hint: 'Add feedback or note...',
                          minLines: 3,
                          maxLines: 3,
                        ),
                        const SizedBox(height: 14),

                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Author',
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  UiTextField(
                                    controller: _authorController,
                                    hint: 'Name or Handle',
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Status',
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  UiSelect<AnnotationPinStatus>(
                                    items: {
                                      for (final status
                                          in AnnotationPinStatus.values)
                                        status.name.toUpperCase(): status,
                                    },
                                    value: _status,
                                    label: 'STATUS',
                                    onChanged: (value) {
                                      if (value != null) {
                                        setState(() => _status = value);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Marker Color',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: _presetColors.map((color) {
                            final selected =
                                _color.toARGB32() == color.toARGB32();
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () => setState(() => _color = color),
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: selected
                                          ? tokens.handle
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: selected
                                      ? Icon(
                                          Icons.check,
                                          size: 14,
                                          color: tokens.handle,
                                        )
                                      : null,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.panelElevated,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(color: tokens.panelBorder),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _isResolved
                                        ? Icons.check_circle
                                        : Icons.radio_button_unchecked,
                                    color: _isResolved
                                        ? tokens.success
                                        : tokens.textMuted,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _isResolved
                                        ? 'Resolved'
                                        : 'Mark as Resolved',
                                    style: TextStyle(
                                      color: _isResolved
                                          ? tokens.success
                                          : tokens.text,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              FSwitch(
                                value: _isResolved,
                                onChange: (value) =>
                                    setState(() => _isResolved = value),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Created: $timeFormatted',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Footer Actions
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: tokens.panelBorder),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UiButton(
                          onPressed: () {
                            widget.onDelete();
                            Navigator.of(context).pop();
                          },
                          variant: FButtonVariant.destructive,
                          prefix: const Icon(Icons.delete_outline, size: 16),
                          child: const Text('Delete Pin'),
                        ),
                        Row(
                          children: [
                            UiButton(
                              onPressed: () => Navigator.of(context).pop(),
                              variant: FButtonVariant.ghost,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            UiButton(
                              onPressed: _submit,
                              variant: FButtonVariant.primary,
                              child: const Text('Save Changes'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
