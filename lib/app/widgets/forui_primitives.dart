import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';

import '../theme.dart';
import '../theme_mode_provider.dart';

class UiPageScaffold extends StatelessWidget {
  final Widget child;
  final Widget title;
  final Widget? leading;
  final List<Widget> actions;
  final bool childPad;
  final bool showHeader;

  const UiPageScaffold({
    required this.child,
    required this.title,
    this.leading,
    this.actions = const [],
    this.childPad = false,
    this.showHeader = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final headerTitle = leading == null
        ? title
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading!,
              const SizedBox(width: 8),
              Flexible(child: title),
            ],
          );

    return FScaffold(
      childPad: childPad,
      header: showHeader
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.panel,
                border: Border(bottom: BorderSide(color: tokens.panelBorder)),
              ),
              child: FHeader(title: headerTitle, suffixes: actions),
            )
          : null,
      child: child,
    );
  }
}

class UiSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final BorderRadiusGeometry? borderRadius;
  final bool bordered;

  const UiSurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderRadius,
    this.bordered = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? tokens.panel,
        borderRadius: borderRadius ?? BorderRadius.circular(tokens.panelRadius),
        border: bordered ? Border.all(color: tokens.panelBorder) : null,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class UiSectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const UiSectionHeader({required this.title, this.trailing, super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: context.theme.typography.body.xs.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class UiButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final FButtonVariant variant;
  final FButtonSizeVariant size;
  final MainAxisSize mainAxisSize;
  final Widget? prefix;
  final Widget? suffix;
  final String? semanticsLabel;

  const UiButton({
    required this.child,
    required this.onPressed,
    this.variant = FButtonVariant.primary,
    this.size = FButtonSizeVariant.md,
    this.mainAxisSize = MainAxisSize.min,
    this.prefix,
    this.suffix,
    this.semanticsLabel,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final action = onPressed;
    return FAccessibilityScope(
      data: const FAccessibility(
        accessibleNavigation: false,
        motion: FAccessibilityMotion.all,
        focusHighlight: true,
      ),
      child: FButton(
        onPress: action,
        variant: variant,
        size: size,
        prefix: prefix,
        suffix: suffix,
        semanticsLabel: semanticsLabel,
        semanticsTooltip: semanticsLabel,
        mainAxisSize: mainAxisSize,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              action?.call();
              return null;
            },
          ),
        },
        style: const FButtonStyleDelta.delta(
          contentStyle: FButtonContentStyleDelta.delta(
            padding: EdgeInsetsGeometryDelta.value(
              EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
            spacing: 4,
          ),
        ),
        child: child,
      ),
    );
  }
}

class UiIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final FButtonVariant variant;
  final FButtonSizeVariant size;
  final bool selected;

  const UiIconButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.variant = FButtonVariant.ghost,
    this.size = FButtonSizeVariant.sm,
    this.selected = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final action = onPressed;
    return Tooltip(
      message: tooltip,
      child: FAccessibilityScope(
        data: const FAccessibility(
          accessibleNavigation: false,
          motion: FAccessibilityMotion.all,
          focusHighlight: true,
        ),
        child: FButton.icon(
          onPress: action,
          variant: variant,
          size: size,
          selected: selected,
          semanticsLabel: tooltip,
          semanticsTooltip: tooltip,
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                action?.call();
                return null;
              },
            ),
          },
          child: Icon(icon),
        ),
      ),
    );
  }
}

class UiMenuAction<T> {
  final T value;
  final String label;
  final IconData icon;
  final bool enabled;
  final bool selected;
  final bool destructive;
  final Widget? suffix;
  final bool rowInteractive;

  const UiMenuAction({
    required this.value,
    required this.label,
    required this.icon,
    this.enabled = true,
    this.selected = false,
    this.destructive = false,
    this.suffix,
    this.rowInteractive = true,
  });
}

class UiMenuButton<T> extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final List<UiMenuAction<T>> items;
  final ValueChanged<T> onSelected;
  final Key? buttonKey;

  const UiMenuButton({
    required this.tooltip,
    required this.icon,
    required this.items,
    required this.onSelected,
    this.buttonKey,
    super.key,
  });

  @override
  Widget build(BuildContext context) => FPopoverMenu(
    semanticsLabel: '$tooltip menu',
    menuBuilder: (_, controller, _) => [
      FItemGroupMixin.group(
        children: [
          for (final item in items)
            FItemMixin.item(
              title: Text(item.label),
              prefix: Icon(item.icon),
              variant: item.destructive
                  ? FItemVariant.destructive
                  : FItemVariant.primary,
              enabled: item.enabled,
              selected: item.selected,
              semanticsLabel: item.label,
              suffix: item.suffix,
              onPress: item.enabled && item.rowInteractive
                  ? () {
                      onSelected(item.value);
                      unawaited(controller.hide());
                    }
                  : null,
            ),
        ],
      ),
    ],
    builder: (_, controller, _) => UiIconButton(
      key: buttonKey,
      icon: icon,
      tooltip: tooltip,
      onPressed: controller.toggle,
    ),
  );
}

Future<T?> showUiContextMenu<T>({
  required BuildContext context,
  required Offset position,
  required String semanticsLabel,
  required List<UiMenuAction<T>> items,
}) {
  final result = Completer<T?>();
  late final OverlayEntry entry;
  var entryDisposed = false;

  void close([T? value]) {
    if (!result.isCompleted) result.complete(value);
    if (entryDisposed) return;
    entryDisposed = true;
    if (entry.mounted) entry.remove();
    entry.dispose();
  }

  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: position.dx,
      top: position.dy,
      child: _UiContextMenu(
        semanticsLabel: semanticsLabel,
        items: items,
        onSelected: close,
        onDismiss: close,
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  return result.future;
}

class _UiContextMenu<T> extends StatefulWidget {
  final String semanticsLabel;
  final List<UiMenuAction<T>> items;
  final ValueChanged<T> onSelected;
  final VoidCallback onDismiss;

  const _UiContextMenu({
    required this.semanticsLabel,
    required this.items,
    required this.onSelected,
    required this.onDismiss,
  });

  @override
  State<_UiContextMenu<T>> createState() => _UiContextMenuState<T>();
}

class _UiContextMenuState<T> extends State<_UiContextMenu<T>>
    with SingleTickerProviderStateMixin {
  late final FPopoverController _controller;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    // Do not show the portal while its OverlayEntry is still mounting. This
    // avoids asking OverlayPortal to attach its deferred child across two
    // render trees during the same mount pass.
    _controller = FPopoverController(vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_closing) unawaited(_controller.show());
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _select(T value) {
    if (_closing) return;
    _closing = true;
    unawaited(_hideThen(() => widget.onSelected(value)));
  }

  void _dismiss() {
    if (_closing) return;
    _closing = true;
    // FPopover starts hiding before invoking onTapHide. Wait for the
    // controller to finish so the root OverlayEntry is not removed while its
    // OverlayPortal child is still attached.
    unawaited(_waitForDismissal());
  }

  Future<void> _hideThen(VoidCallback callback) async {
    await _controller.hide();
    if (mounted) callback();
  }

  Future<void> _waitForDismissal() async {
    while (mounted && _controller.status != AnimationStatus.dismissed) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted) widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) => FPopoverMenu(
    control: FPopoverControl.managed(controller: _controller),
    menuAnchor: Alignment.topLeft,
    childAnchor: Alignment.topLeft,
    semanticsLabel: widget.semanticsLabel,
    onTapHide: _dismiss,
    menuBuilder: (_, __, ___) => [
      FItemGroupMixin.group(
        children: [
          for (final item in widget.items)
            FItemMixin.item(
              title: Text(item.label),
              prefix: Icon(item.icon),
              variant: item.destructive
                  ? FItemVariant.destructive
                  : FItemVariant.primary,
              enabled: item.enabled,
              selected: item.selected,
              semanticsLabel: item.label,
              onPress: item.enabled ? () => _select(item.value) : null,
            ),
        ],
      ),
    ],
    child: const SizedBox(width: 1, height: 1),
  );
}

class UiBadge extends StatelessWidget {
  final String label;
  final FBadgeVariant variant;

  const UiBadge(this.label, {this.variant = FBadgeVariant.outline, super.key});

  @override
  Widget build(BuildContext context) =>
      FBadge(variant: variant, child: Text(label));
}

class UiTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? description;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;
  final bool enabled;
  final bool obscureText;
  final bool expands;
  final int? minLines;
  final int? maxLines;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;
  final FocusNode? focusNode;
  final VoidCallback? onEditingComplete;
  final bool readOnly;
  final Widget? prefix;
  final bool clearable;

  const UiTextField({
    this.controller,
    this.label,
    this.hint,
    this.description,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.autofocus = false,
    this.enabled = true,
    this.obscureText = false,
    this.expands = false,
    this.minLines = 1,
    this.maxLines = 1,
    this.textAlign = TextAlign.start,
    this.textAlignVertical,
    this.focusNode,
    this.onEditingComplete,
    this.readOnly = false,
    this.prefix,
    this.clearable = false,
    super.key,
  });

  Widget _buildClearIcon(
    BuildContext context,
    FTextFieldStyle style,
    VoidCallback clear,
  ) => FTextField.defaultClearIconBuilder(context, style, () {
    clear();
    onChanged?.call('');
  });

  @override
  Widget build(BuildContext context) {
    final control = FTextFieldControl.managed(
      controller: controller,
      onChange: onChanged == null ? null : (value) => onChanged!(value.text),
    );
    final field = obscureText
        ? FTextField.password(
            control: control,
            label: label == null ? null : Text(label!),
            hint: hint,
            description: description == null ? null : Text(description!),
            keyboardType: keyboardType,
            textInputAction: textInputAction ?? TextInputAction.next,
            inputFormatters: inputFormatters,
            autofocus: autofocus,
            enabled: enabled,
            focusNode: focusNode,
            readOnly: readOnly,
            textAlign: textAlign,
            textAlignVertical: textAlignVertical,
            onEditingComplete: onEditingComplete,
            onSubmit: onSubmitted,
            prefixBuilder: prefix == null
                ? null
                : (context, style, _, variants) => FTextField.prefixIconBuilder(
                    context,
                    style,
                    variants,
                    prefix!,
                  ),
            clearable: clearable
                ? (value) => value.text.isNotEmpty
                : FTextField.defaultClearable,
            clearIconBuilder: _buildClearIcon,
          )
        : (expands ||
              (minLines ?? 1) > 1 ||
              (maxLines != null && maxLines! > 1))
        ? FTextField.multiline(
            control: control,
            label: label == null ? null : Text(label!),
            hint: hint,
            description: description == null ? null : Text(description!),
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            inputFormatters: inputFormatters,
            autofocus: autofocus,
            enabled: enabled,
            focusNode: focusNode,
            readOnly: readOnly,
            textAlign: textAlign,
            textAlignVertical: textAlignVertical,
            onEditingComplete: onEditingComplete,
            minLines: expands ? null : minLines,
            maxLines: expands ? null : maxLines,
            expands: expands,
            onSubmit: onSubmitted,
            prefixBuilder: prefix == null
                ? null
                : (context, style, variants) => FTextField.prefixIconBuilder(
                    context,
                    style,
                    variants,
                    prefix!,
                  ),
            clearable: clearable
                ? (value) => value.text.isNotEmpty
                : FTextField.defaultClearable,
            clearIconBuilder: _buildClearIcon,
          )
        : FTextField(
            control: control,
            label: label == null ? null : Text(label!),
            hint: hint,
            description: description == null ? null : Text(description!),
            keyboardType: keyboardType,
            textInputAction: textInputAction ?? TextInputAction.done,
            inputFormatters: inputFormatters,
            autofocus: autofocus,
            enabled: enabled,
            focusNode: focusNode,
            readOnly: readOnly,
            textAlign: textAlign,
            textAlignVertical: textAlignVertical,
            onEditingComplete: onEditingComplete,
            onSubmit: onSubmitted,
            prefixBuilder: prefix == null
                ? null
                : (context, style, variants) => FTextField.prefixIconBuilder(
                    context,
                    style,
                    variants,
                    prefix!,
                  ),
            clearable: clearable
                ? (value) => value.text.isNotEmpty
                : FTextField.defaultClearable,
            clearIconBuilder: _buildClearIcon,
          );
    return FAccessibilityScope(
      data: const FAccessibility(
        accessibleNavigation: false,
        motion: FAccessibilityMotion.all,
        focusHighlight: true,
      ),
      child: field,
    );
  }
}

class UiSelect<T> extends StatelessWidget {
  final Map<String, T> items;
  final T? value;
  final ValueChanged<T?> onChanged;
  final String? label;
  final String? hint;
  final bool enabled;

  const UiSelect({
    required this.items,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.enabled = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) => FSelect<T>(
    items: items,
    control: FSelectControl<T>.lifted(value: value, onChange: onChanged),
    label: label == null ? null : Text(label!),
    hint: hint,
    enabled: enabled,
  );
}

class UiEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const UiEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: tokens.textMuted),
            const SizedBox(height: 16),
            Text(
              title,
              style: context.theme.typography.body.lg.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.textMuted),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

class UiThemeModeButton extends ConsumerWidget {
  const UiThemeModeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final icon = switch (mode) {
      ThemeMode.system => Icons.brightness_auto_outlined,
      ThemeMode.light => Icons.light_mode_outlined,
      ThemeMode.dark => Icons.dark_mode_outlined,
    };
    return UiIconButton(
      icon: icon,
      tooltip: 'Theme: ${themeModeLabel(mode)} (click to change)',
      onPressed: () =>
          ref.read(themeModeProvider.notifier).setMode(nextThemeMode(mode)),
    );
  }
}

class UiLoadingState extends StatelessWidget {
  const UiLoadingState({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: FCircularProgress());
}

Future<T?> showUiDialog<T>({
  required BuildContext context,
  required Widget Function(BuildContext context) builder,
}) => showFDialog<T>(
  context: context,
  builder: (context, _, __) => builder(context),
);

Future<DateTime?> showUiDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) => showUiDialog<DateTime>(
  context: context,
  builder: (_) => _UiDatePickerDialog(
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
  ),
);

class _UiDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  const _UiDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  @override
  State<_UiDatePickerDialog> createState() => _UiDatePickerDialogState();
}

class _UiDatePickerDialogState extends State<_UiDatePickerDialog> {
  late DateTime _selectedDate;
  late final DateTime _firstDate;
  late final DateTime _lastDate;

  @override
  void initState() {
    super.initState();
    _firstDate = _dateOnly(widget.firstDate);
    _lastDate = _dateOnly(widget.lastDate);
    assert(!_lastDate.isBefore(_firstDate));
    final initialDate = _dateOnly(widget.initialDate);
    _selectedDate = initialDate.isBefore(_firstDate)
        ? _firstDate
        : initialDate.isAfter(_lastDate)
        ? _lastDate
        : initialDate;
  }

  @override
  Widget build(BuildContext context) => FDialog(
    constraints: const BoxConstraints(minWidth: 340, maxWidth: 420),
    semanticsLabel: 'Select date',
    builder: (context, style) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Select date', style: style.titleTextStyle),
          ),
          const SizedBox(height: 12),
          FCalendar.grid(
            fixedWeeks: true,
            style: const FCalendarStyleDelta.delta(
              dayPickerStyle: FCalendarDayPickerStyleDelta.delta(
                daySize: Size(38, 38),
              ),
            ),
            control: FGridCalendarControl(
              start: _firstDate,
              today: _selectedDate,
              initial: _selectedDate,
              end: _lastDate,
            ),
            selectionControl: FDateSelectionControl.liftedSingle(
              value: _selectedDate,
              toggleable: false,
              onChange: (date) {
                if (date != null) setState(() => _selectedDate = date);
              },
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              UiButton(
                onPressed: () => Navigator.of(context).pop(),
                variant: FButtonVariant.ghost,
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              UiButton(
                onPressed: () => Navigator.of(context).pop(_selectedDate),
                child: const Text('Select'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<TimeOfDay?> showUiTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) => showUiDialog<TimeOfDay>(
  context: context,
  builder: (_) => _UiTimePickerDialog(initialTime: initialTime),
);

class _UiTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;

  const _UiTimePickerDialog({required this.initialTime});

  @override
  State<_UiTimePickerDialog> createState() => _UiTimePickerDialogState();
}

class _UiTimePickerDialogState extends State<_UiTimePickerDialog> {
  late FTime _selectedTime;

  @override
  void initState() {
    super.initState();
    _selectedTime = FTime(widget.initialTime.hour, widget.initialTime.minute);
  }

  @override
  Widget build(BuildContext context) => FDialog(
    constraints: const BoxConstraints(minWidth: 340, maxWidth: 420),
    semanticsLabel: 'Select time',
    builder: (context, style) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Select time', style: style.titleTextStyle),
          ),
          const SizedBox(height: 12),
          FTimePicker(
            control: FTimePickerControl.lifted(
              time: _selectedTime,
              onChange: (time) => setState(() => _selectedTime = time),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              UiButton(
                onPressed: () => Navigator.of(context).pop(),
                variant: FButtonVariant.ghost,
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              UiButton(
                onPressed: () => Navigator.of(context).pop(
                  TimeOfDay(
                    hour: _selectedTime.hour,
                    minute: _selectedTime.minute,
                  ),
                ),
                child: const Text('Select'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

DateTime _dateOnly(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

enum UiToastVariant { info, success, warning, error }

void showUiToast(
  BuildContext context,
  String message, {
  UiToastVariant variant = UiToastVariant.info,
  Duration duration = const Duration(seconds: 4),
}) {
  final toastVariant = switch (variant) {
    UiToastVariant.info => FToastVariant.primary,
    UiToastVariant.success => FToastVariant.primary,
    UiToastVariant.warning => FToastVariant.primary,
    UiToastVariant.error => FToastVariant.destructive,
  };
  showFToast(
    context: context,
    title: Text(message),
    variant: toastVariant,
    duration: duration,
  );
}
