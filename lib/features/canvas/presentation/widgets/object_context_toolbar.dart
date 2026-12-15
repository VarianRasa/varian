import 'dart:async';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/math_node_engine.dart';
import 'package:varian/features/canvas/domain/nodes/node_morpher.dart';
import 'package:varian/features/canvas/presentation/dialogs/frame_preset_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/floating_appearance_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/shape_preset_popover.dart';
import 'package:varian/features/canvas/utils/color_swatch_utils.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';
import 'package:varian/features/media/media_size_presets.dart';
import 'package:varian/features/media/universal_media_classifier.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';

/// Miro-style floating context settings bar anchored above a selected canvas
/// object. Adapts its primary controls to each tool/node type and always
/// exposes universal Comment, Lock, Duplicate, and Delete actions.
class CanvasObjectContextToolbar extends StatelessWidget {
  final CanvasNode node;
  final bool readOnly;
  final bool canComment;
  final ValueChanged<CanvasNode> onUpdateNode;
  final VoidCallback onPrimaryEdit;
  final VoidCallback? onCreateComponentInstance;
  final VoidCallback? onGoToMainComponent;
  final VoidCallback onAddComment;
  final VoidCallback onToggleLock;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final VoidCallback? onRunAiFlow;
  final VoidCallback? onExecuteActionButton;
  final VoidCallback? onEditUrl;
  final VoidCallback? onExportDocument;
  final VoidCallback? onDocumentPageSettings;
  final VoidCallback? onOpenLinkedNote;
  final VoidCallback? onSendToNote;
  final VoidCallback? onUploadUniversalFile;
  final ValueChanged<String>? onSubmitUniversalUrl;
  final VoidCallback? onToggleMediaViewMode;
  final bool isCodeBlockEditing;
  final bool isCodeBlockEditorPinned;
  final VoidCallback? onToggleCodeBlockEditorPin;
  final VoidCallback? onCancelCodeBlockEdit;
  final Widget Function(BuildContext context, VoidCallback close)?
  allPropertiesPopoverBuilder;
  final ValueChanged<String>? onExportFormat;
  final VoidCallback? onPresentFrame;

  const CanvasObjectContextToolbar({
    super.key,
    required this.node,
    required this.readOnly,
    required this.canComment,
    required this.onUpdateNode,
    required this.onPrimaryEdit,
    this.onCreateComponentInstance,
    this.onGoToMainComponent,
    required this.onAddComment,
    required this.onToggleLock,
    required this.onDuplicate,
    required this.onDelete,
    this.onRunAiFlow,
    this.onExecuteActionButton,
    this.onEditUrl,
    this.onExportDocument,
    this.onDocumentPageSettings,
    this.onOpenLinkedNote,
    this.onSendToNote,
    this.onUploadUniversalFile,
    this.onSubmitUniversalUrl,
    this.onToggleMediaViewMode,
    this.isCodeBlockEditing = false,
    this.isCodeBlockEditorPinned = false,
    this.onToggleCodeBlockEditorPin,
    this.onCancelCodeBlockEdit,
    this.allPropertiesPopoverBuilder,
    this.onExportFormat,
    this.onPresentFrame,
  });

  static const _stickySwatches = <Color>[
    Color(0xFFFEF08A),
    Color(0xFFDBEAFE),
    Color(0xFFDCFCE7),
    Color(0xFFFCE7F3),
    Color(0xFFFED7AA),
  ];

  static const _accentSwatches = <Color>[
    Color(0xFF0F172A),
    Color(0xFF2563EB),
    Color(0xFF0D9488),
    Color(0xFFF97316),
    Color(0xFFDC2626),
    Color(0xFFFFFFFF),
  ];

  static const _actionButtonTypeLabels = <CanvasActionButtonType, String>{
    CanvasActionButtonType.jumpToFrame: 'Frame',
    CanvasActionButtonType.jumpToBookmark: 'Bookmark',
    CanvasActionButtonType.runCommand: 'Command',
    CanvasActionButtonType.openUrl: 'Open URL',
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final universalSourceControls = isUniversalMediaNode(node)
        ? _buildUniversalSourceControls(context, tokens)
        : const <Widget>[];
    final typeControls = _buildToolSpecificControls(context, tokens);
    final morphVariants = NodeMorpher.variantsFor(node.type);
    final toolControls = <Widget>[
      if (morphVariants.isNotEmpty) ...[
        _buildMorphVariantControl(context, tokens, variants: morphVariants),
        _divider(tokens),
      ],
      ...universalSourceControls,
      if (universalSourceControls.isNotEmpty && typeControls.isNotEmpty)
        _divider(tokens),
      ...typeControls,
    ];

    final linkedNoteId = node.payload is DocumentPayload
        ? NotesCanvasBridge.extractLinkedNoteIdFromNode(node)
        : null;
    return Material(
      color: Colors.transparent,
      child: Container(
        key: ValueKey('canvas-object-context-bar-${node.id}'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
          boxShadow: AppShadows.dock(tokens, dark: isDark),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!node.locked && !readOnly) ...[
                if (toolControls.isNotEmpty) ...[
                  ...toolControls,
                  _divider(tokens),
                ],
                FloatingPopoverTrigger(
                  selectionKey: node.id,
                  builder: (context, isOpen, toggle) => UiPressable(
                    key: const ValueKey('context-bar-appearance-trigger'),
                    onTap: toggle,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: isOpen ? tokens.accentSoft : tokens.panel,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: isOpen
                              ? tokens.accent.withValues(alpha: 0.45)
                              : tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.palette,
                            size: 14,
                            color: isOpen ? tokens.accent : tokens.textMuted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${node.width.round()}×${node.height.round()} · ${(node.opacity * 100).round()}%',
                            style: TextStyle(
                              color: isOpen ? tokens.text : tokens.textMuted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  popoverBuilder: (popoverContext, close) =>
                      FigmaAppearancePopover(
                        node: node,
                        onUpdateNode: onUpdateNode,
                        onClose: close,
                        onExportFormat: onExportFormat,
                      ),
                ),
                if (allPropertiesPopoverBuilder != null) ...[
                  const SizedBox(width: 4),
                  FloatingPopoverTrigger(
                    selectionKey: node.id,
                    builder: (context, isOpen, toggle) => UiIconButton(
                      key: const ValueKey('context-bar-all-properties-trigger'),
                      icon: LucideIcons.slidersHorizontal,
                      tooltip: 'Tool & Advanced Settings',
                      size: UiButtonSize.sm,
                      selected: isOpen,
                      onPressed: toggle,
                    ),
                    popoverBuilder: (popoverContext, close) => AppFloatingBar(
                      key: const ValueKey('context-bar-all-properties-popover'),
                      elevated: true,
                      padding: EdgeInsets.zero,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 304,
                          maxHeight: 440,
                        ),
                        child: allPropertiesPopoverBuilder!(
                          popoverContext,
                          close,
                        ),
                      ),
                    ),
                  ),
                ],
                _divider(tokens),
              ],
              if ((node.locked || readOnly) &&
                  linkedNoteId != null &&
                  onOpenLinkedNote != null) ...[
                _pillAction(
                  tokens,
                  key: const ValueKey('context-bar-document-open-note'),
                  icon: LucideIcons.bookOpen,
                  label: 'Open in Notes Vault',
                  onTap: onOpenLinkedNote!,
                ),
                _divider(tokens),
              ],
              if (!readOnly && onSendToNote != null)
                UiIconButton(
                  key: const ValueKey('canvas-send-selection-to-note'),
                  icon: LucideIcons.squarePen,
                  tooltip: 'Send Selection to Note',
                  size: UiButtonSize.sm,
                  onPressed: onSendToNote,
                ),
              if (canComment)
                UiIconButton(
                  key: const ValueKey('context-bar-comment'),
                  icon: LucideIcons.messageCircle,
                  tooltip: 'Add Comment',
                  size: UiButtonSize.sm,
                  onPressed: onAddComment,
                ),
              if (!readOnly) ...[
                UiIconButton(
                  key: const ValueKey('context-bar-visibility'),
                  icon: node.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                  tooltip: node.visible ? 'Hide' : 'Show',
                  size: UiButtonSize.sm,
                  selected: !node.visible,
                  onPressed: () =>
                      onUpdateNode(node.copyWith(visible: !node.visible)),
                ),
                UiIconButton(
                  key: const ValueKey('context-bar-lock'),
                  icon: node.locked ? LucideIcons.lock : LucideIcons.lockOpen,
                  tooltip: node.locked ? 'Unlock' : 'Lock',
                  size: UiButtonSize.sm,
                  selected: node.locked,
                  onPressed: onToggleLock,
                ),
                if (!node.locked) ...[
                  UiIconButton(
                    key: const ValueKey('context-bar-duplicate'),
                    icon: LucideIcons.files,
                    tooltip: 'Duplicate (Ctrl+D)',
                    size: UiButtonSize.sm,
                    onPressed: onDuplicate,
                  ),
                  UiIconButton(
                    key: const ValueKey('context-bar-delete'),
                    icon: LucideIcons.delete,
                    tooltip: 'Delete (Del)',
                    size: UiButtonSize.sm,
                    onPressed: onDelete,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _divider(AppTokens tokens) => Container(
    width: AppBorder.thin,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: tokens.panelBorder,
  );

  List<Widget> _buildUniversalSourceControls(
    BuildContext context,
    AppTokens tokens,
  ) {
    final controls = <Widget>[];
    if (onUploadUniversalFile != null) {
      controls.add(
        UiIconButton(
          key: const ValueKey('context-bar-media-upload-file'),
          icon: LucideIcons.upload,
          tooltip: 'Upload or Replace File',
          size: UiButtonSize.sm,
          onPressed: onUploadUniversalFile,
        ),
      );
    }
    if (onSubmitUniversalUrl != null) {
      if (controls.isNotEmpty) {
        controls.add(const SizedBox(width: 4));
      }
      controls.add(
        _InlineToolbarUrlInput(
          nodeId: node.id,
          initialUrl: extractUniversalUrl(node.payload),
          onSubmit: onSubmitUniversalUrl!,
        ),
      );
    }
    final activePreset = MediaSizePresetsCatalog.matchBySize(
      node.width,
      node.height,
    );
    if (controls.isNotEmpty) {
      controls.add(const SizedBox(width: 4));
    }
    controls.add(
      _pillAction(
        tokens,
        key: const ValueKey('context-bar-media-preset'),
        icon: LucideIcons.scaling,
        label: activePreset?.name ?? 'Size',
        onTap: () {
          showUiDialog(
            context: context,
            builder: (_) => MediaSizePresetDialog(
              currentPreset: activePreset,
              initialCategory:
                  MediaSizePresetsCatalog.defaultCategoryForPayload(
                    node.payload,
                  ),
              onSelectPreset: (_, newW, newH) {
                onUpdateNode(node.copyWith(width: newW, height: newH));
              },
            ),
          );
        },
      ),
    );
    return controls;
  }

  List<Widget> _buildUniversalDescriptionControls(
    AppTokens tokens, {
    required Key toggleKey,
    required Key placementKey,
  }) {
    final snapshot = extractUniversalDescription(node.payload);
    final hasDescription =
        snapshot.show || (snapshot.text?.trim().isNotEmpty ?? false);
    final isInside = snapshot.placement == 'inside';
    return [
      UiIconButton(
        key: toggleKey,
        icon: LucideIcons.fileText,
        tooltip: snapshot.show ? 'Hide Description' : 'Add Description',
        size: UiButtonSize.sm,
        selected: snapshot.show,
        onPressed: () => onUpdateNode(
          node.copyWith(
            payload: applyUniversalDescription(
              node.payload,
              snapshot.copyWith(show: !snapshot.show),
            ),
          ),
        ),
      ),
      if (hasDescription) ...[
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: placementKey,
          icon: isInside
              ? LucideIcons.arrowDownToLine
              : LucideIcons.arrowUpRight,
          label: isInside ? 'Inside' : 'Outside',
          onTap: () => onUpdateNode(
            node.copyWith(
              payload: applyUniversalDescription(
                node.payload,
                snapshot.copyWith(
                  placement: isInside ? 'outside' : 'inside',
                  show: true,
                ),
              ),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _swatchRow(
    AppTokens tokens, {
    required List<Color> colors,
    required Color selected,
    required ValueChanged<Color> onPick,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final c in colors)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: UiPressable(
            onTap: () => onPick(c),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: c.toARGB32() == selected.toARGB32()
                      ? tokens.accent
                      : tokens.panelBorder,
                  width: c.toARGB32() == selected.toARGB32() ? 2.0 : 1.0,
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _pillAction(
    AppTokens tokens, {
    IconData? icon,
    required String label,
    required VoidCallback onTap,
    bool selected = true,
    Key? key,
  }) => UiPressable(
    key: key,
    onTap: onTap,
    borderRadius: BorderRadius.circular(AppRadius.pill),
    child: Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: selected ? tokens.accentSoft : tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: selected
              ? tokens.accent.withValues(alpha: 0.35)
              : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 14,
              color: selected ? tokens.accent : tokens.textMuted,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: selected ? tokens.text : tokens.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _sizeStepper(
    AppTokens tokens, {
    required int value,
    required VoidCallback onDec,
    required VoidCallback onInc,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      UiIconButton(
        icon: LucideIcons.minus,
        tooltip: 'Decrease size',
        size: UiButtonSize.sm,
        onPressed: onDec,
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(
          '$value',
          style: TextStyle(
            color: tokens.text,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      UiIconButton(
        icon: LucideIcons.plus,
        tooltip: 'Increase size',
        size: UiButtonSize.sm,
        onPressed: onInc,
      ),
    ],
  );

  Widget _buildMorphVariantControl(
    BuildContext context,
    AppTokens tokens, {
    required List<NodeMorphVariant> variants,
  }) {
    final activeVariant = variants.firstWhere(
      (v) => v.targetType == node.type,
      orElse: () => variants.first,
    );
    return FloatingPopoverTrigger(
      selectionKey: '${node.id}-morph',
      builder: (context, isOpen, toggle) => UiPressable(
        key: const ValueKey('context-bar-morph-trigger'),
        onTap: toggle,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: isOpen ? tokens.accentSoft : tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: isOpen
                  ? tokens.accent.withValues(alpha: 0.45)
                  : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                activeVariant.icon,
                size: 13.5,
                color: isOpen ? tokens.accent : tokens.text,
              ),
              const SizedBox(width: 5),
              Text(
                activeVariant.label,
                style: TextStyle(
                  color: tokens.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 3),
              Icon(LucideIcons.chevronDown, size: 12, color: tokens.textMuted),
            ],
          ),
        ),
      ),
      popoverBuilder: (popoverContext, close) => AppFloatingBar(
        key: const ValueKey('context-bar-morph-popover'),
        elevated: true,
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 2,
                ),
                child: Text(
                  NodeMorpher.familyLabelFor(node.type).toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w600,
                    letterSpacing: AppTypography.overlineTracking,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final variant in variants)
                    UiPressable(
                      key: ValueKey(
                        'context-bar-morph-option-${variant.targetType.name}',
                      ),
                      onTap: () {
                        if (variant.targetType != node.type) {
                          onUpdateNode(
                            NodeMorpher.morph(node, variant.targetType),
                          );
                        }
                        close();
                      },
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: variant.targetType == node.type
                              ? tokens.accentSoft
                              : tokens.panel,
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          border: Border.all(
                            color: variant.targetType == node.type
                                ? tokens.accent
                                : tokens.panelBorder,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              variant.icon,
                              size: 13,
                              color: variant.targetType == node.type
                                  ? tokens.accent
                                  : tokens.textMuted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              variant.label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: variant.targetType == node.type
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: tokens.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildToolSpecificControls(
    BuildContext context,
    AppTokens tokens,
  ) {
    final payload = node.payload;

    if (payload is StickyNotePayload) {
      return [
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Note',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
        _sizeStepper(
          tokens,
          value: payload.fontSize.toInt(),
          onDec: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                fontSize: (payload.fontSize - 2).clamp(8.0, 72.0),
              ),
            ),
          ),
          onInc: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                fontSize: (payload.fontSize + 2).clamp(8.0, 72.0),
              ),
            ),
          ),
        ),
        UiIconButton(
          icon: payload.textAlign == TextAlign.center
              ? LucideIcons.alignCenter
              : (payload.textAlign == TextAlign.right
                    ? LucideIcons.alignRight
                    : LucideIcons.alignLeft),
          tooltip: 'Text alignment',
          size: UiButtonSize.sm,
          onPressed: () {
            final next = payload.textAlign == TextAlign.left
                ? TextAlign.center
                : (payload.textAlign == TextAlign.center
                      ? TextAlign.right
                      : TextAlign.left);
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(textAlign: next)),
            );
          },
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _stickySwatches,
          selected: payload.backgroundColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(backgroundColor: c)),
          ),
        ),
      ];
    }

    if (payload is TextPayload) {
      final isBold =
          payload.fontWeight == FontWeight.bold ||
          payload.fontWeight == FontWeight.w900;
      return [
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Text',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
        _sizeStepper(
          tokens,
          value: payload.fontSize.toInt(),
          onDec: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                fontSize: (payload.fontSize - 2).clamp(8.0, 140.0),
              ),
            ),
          ),
          onInc: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                fontSize: (payload.fontSize + 2).clamp(8.0, 140.0),
              ),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.bold,
          tooltip: 'Bold',
          size: UiButtonSize.sm,
          selected: isBold,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                fontWeight: isBold ? FontWeight.normal : FontWeight.bold,
              ),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.italic,
          tooltip: 'Italic',
          size: UiButtonSize.sm,
          selected: payload.fontStyle == FontStyle.italic,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                fontStyle: payload.fontStyle == FontStyle.italic
                    ? FontStyle.normal
                    : FontStyle.italic,
              ),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.underline,
          tooltip: 'Underline',
          size: UiButtonSize.sm,
          selected: payload.underline,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(underline: !payload.underline),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.strikethrough,
          tooltip: 'Strikethrough',
          size: UiButtonSize.sm,
          selected: payload.strikethrough,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(strikethrough: !payload.strikethrough),
            ),
          ),
        ),
        UiIconButton(
          icon: payload.textAlign == TextAlign.center
              ? LucideIcons.alignCenter
              : (payload.textAlign == TextAlign.right
                    ? LucideIcons.alignRight
                    : LucideIcons.alignLeft),
          tooltip: 'Text alignment',
          size: UiButtonSize.sm,
          onPressed: () {
            final next = payload.textAlign == TextAlign.left
                ? TextAlign.center
                : (payload.textAlign == TextAlign.center
                      ? TextAlign.right
                      : TextAlign.left);
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(textAlign: next)),
            );
          },
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _accentSwatches,
          selected: payload.color,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: payload.copyWith(color: c))),
        ),
      ];
    }

    if (payload is FlipCardPayload) {
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-flipcard-flip'),
          icon: LucideIcons.arrowLeftRight,
          label: payload.isFlipped ? 'Show Front' : 'Show Back',
          onTap: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(isFlipped: !payload.isFlipped),
            ),
          ),
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Side Text',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _stickySwatches,
          selected: payload.isFlipped ? payload.backColor : payload.frontColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(
              payload: payload.isFlipped
                  ? payload.copyWith(backColor: c)
                  : payload.copyWith(frontColor: c),
            ),
          ),
        ),
      ];
    }

    if (payload is SpinnerWheelPayload) {
      const easings = ['decelerate', 'dramatic', 'bounce', 'smooth'];
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-spinner-spin'),
          icon: LucideIcons.box,
          label: 'Spin',
          onTap: () {
            final seed =
                DateTime.now().microsecondsSinceEpoch ^
                node.id.hashCode ^
                (payload.selectedIndex ?? 0);
            onUpdateNode(
              node.copyWith(payload: payload.spinDeterministic(seed)),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          icon: LucideIcons.timer,
          label: '${payload.spinDurationSeconds.toStringAsFixed(1)}s',
          onTap: () {
            final next = payload.spinDurationSeconds < 2.5
                ? 3.0
                : (payload.spinDurationSeconds < 4.5 ? 5.0 : 1.5);
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(spinDurationSeconds: next),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          icon: LucideIcons.sparkles,
          label: payload.spinEasing,
          onTap: () {
            final idx = easings.indexOf(payload.spinEasing);
            final next = easings[(idx + 1) % easings.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(spinEasing: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          key: const ValueKey('context-bar-spinner-add-slice'),
          icon: LucideIcons.plus,
          tooltip: 'Add Segment',
          size: UiButtonSize.sm,
          onPressed: () {
            if (payload.segments.length >= 24) return;
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  segments: [
                    ...payload.segments,
                    'Option ${payload.segments.length + 1}',
                  ],
                ),
              ),
            );
          },
        ),
      ];
    }

    if (payload is CodeBlockPayload) {
      const langs = ['dart', 'typescript', 'python', 'json', 'sql', 'bash'];
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.code,
          label: payload.language.toUpperCase(),
          onTap: () {
            final idx = langs.indexOf(payload.language);
            final next = langs[(idx + 1) % langs.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(language: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.listOrdered,
          tooltip: 'Toggle line numbers',
          size: UiButtonSize.sm,
          selected: payload.showLineNumbers,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                showLineNumbers: !payload.showLineNumbers,
              ),
            ),
          ),
        ),
        if (isCodeBlockEditing && onToggleCodeBlockEditorPin != null)
          UiIconButton(
            key: const ValueKey('context-bar-code-block-editor-pin'),
            icon: LucideIcons.pin,
            tooltip: isCodeBlockEditorPinned
                ? 'Unpin Code Editor'
                : 'Pin Code Editor in Place',
            size: UiButtonSize.sm,
            selected: isCodeBlockEditorPinned,
            onPressed: onToggleCodeBlockEditorPin,
          ),
        if (isCodeBlockEditing && onCancelCodeBlockEdit != null)
          UiIconButton(
            icon: LucideIcons.x,
            tooltip: 'Cancel Code Edit',
            size: UiButtonSize.sm,
            onPressed: onCancelCodeBlockEdit,
          ),
        UiIconButton(
          icon: isCodeBlockEditing ? LucideIcons.check : LucideIcons.pencil,
          tooltip: isCodeBlockEditing ? 'Save Code' : 'Edit Code',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
      ];
    }

    if (payload is ActionButtonPayload) {
      return [
        if (onExecuteActionButton != null) ...[
          _pillAction(
            tokens,
            icon: LucideIcons.play,
            label: 'Run',
            onTap: onExecuteActionButton!,
          ),
          const SizedBox(width: 4),
        ],
        PopupMenuButton<CanvasActionButtonType>(
          key: const ValueKey('context-bar-action-type'),
          tooltip: 'Choose action type',
          initialValue: payload.actionType,
          onSelected: (actionType) => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(actionType: actionType, targetId: null),
            ),
          ),
          itemBuilder: (context) => [
            for (final entry in _actionButtonTypeLabels.entries)
              PopupMenuItem<CanvasActionButtonType>(
                value: entry.key,
                child: Row(
                  children: [
                    Icon(
                      entry.key == payload.actionType
                          ? LucideIcons.check
                          : LucideIcons.zap,
                      size: 14,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(entry.value),
                  ],
                ),
              ),
          ],
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.zap, size: 14, color: tokens.textMuted),
                const SizedBox(width: 4),
                Text(
                  _actionButtonTypeLabels[payload.actionType]!,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  LucideIcons.chevronDown,
                  size: 12,
                  color: tokens.textMuted,
                ),
              ],
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _accentSwatches,
          selected: payload.accentColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(accentColor: c)),
          ),
        ),
      ];
    }

    if (payload is ShapePayload) {
      final isLineOrArrow =
          node.type == NodeType.line || node.type == NodeType.arrow;
      if (isLineOrArrow) {
        final routingLabel = switch (payload.lineRouting) {
          LineRouting.straight => 'Straight',
          LineRouting.orthogonal => 'Elbow',
          LineRouting.curved => 'Curved',
        };
        final styleLabel = switch (payload.strokeStyle) {
          StrokeStyle.solid => 'Solid',
          StrokeStyle.dashed => 'Dashed',
          StrokeStyle.dotted => 'Dotted',
          StrokeStyle.draw => 'Draw',
        };
        return [
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-line-routing'),
            icon: LucideIcons.chartBar,
            label: routingLabel,
            onTap: () {
              const values = LineRouting.values;
              final next =
                  values[(values.indexOf(payload.lineRouting) + 1) %
                      values.length];
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(lineRouting: next)),
              );
            },
          ),
          const SizedBox(width: 4),
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-line-style'),
            icon: LucideIcons.penLine,
            label: styleLabel,
            onTap: () {
              const values = StrokeStyle.values;
              final next =
                  values[(values.indexOf(payload.strokeStyle) + 1) %
                      values.length];
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(strokeStyle: next)),
              );
            },
          ),
          const SizedBox(width: 4),
          UiIconButton(
            key: const ValueKey('context-bar-line-start-marker'),
            icon: LucideIcons.chevronLeft,
            iconWidget: LineMarkerGlyph(
              marker: payload.startMarker,
              isStart: true,
            ),
            tooltip: 'Start Head: ${payload.startMarker.name}',
            size: UiButtonSize.sm,
            selected: payload.startMarker != LineMarker.none,
            onPressed: () {
              const values = LineMarker.values;
              final next =
                  values[(values.indexOf(payload.startMarker) + 1) %
                      values.length];
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(startMarker: next)),
              );
            },
          ),
          UiIconButton(
            key: const ValueKey('context-bar-line-end-marker'),
            icon: LucideIcons.chevronRight,
            iconWidget: LineMarkerGlyph(
              marker: payload.endMarker,
              isStart: false,
            ),
            tooltip: 'End Head: ${payload.endMarker.name}',
            size: UiButtonSize.sm,
            selected: payload.endMarker != LineMarker.none,
            onPressed: () {
              const values = LineMarker.values;
              final next =
                  values[(values.indexOf(payload.endMarker) + 1) %
                      values.length];
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(endMarker: next)),
              );
            },
          ),
          _sizeStepper(
            tokens,
            value: payload.strokeWidth.round(),
            onDec: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  strokeWidth: (payload.strokeWidth - 1).clamp(1.0, 24.0),
                ),
              ),
            ),
            onInc: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  strokeWidth: (payload.strokeWidth + 1).clamp(1.0, 24.0),
                ),
              ),
            ),
          ),
          _divider(tokens),
          _swatchRow(
            tokens,
            colors: _accentSwatches,
            selected: payload.stroke,
            onPick: (c) => onUpdateNode(
              node.copyWith(payload: payload.copyWith(stroke: c)),
            ),
          ),
        ];
      }

      final activeShape = resolveShapeDefinitionForNode(node);
      final styleLabel = switch (payload.strokeStyle) {
        StrokeStyle.solid => 'Solid',
        StrokeStyle.dashed => 'Dashed',
        StrokeStyle.dotted => 'Dotted',
        StrokeStyle.draw => 'Draw',
      };
      return [
        FloatingPopoverTrigger(
          selectionKey: node.id,
          builder: (context, isOpen, toggle) => Tooltip(
            message: 'Change Shape Type (${activeShape.name})',
            waitDuration: const Duration(milliseconds: 350),
            child: UiPressable(
              key: const ValueKey('context-bar-shape-type-trigger'),
              onTap: toggle,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(
                  color: isOpen ? tokens.accentSoft : tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: isOpen
                        ? tokens.accent.withValues(alpha: 0.45)
                        : tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ShapeDefinitionPreviewGlyph(
                      shape: activeShape,
                      size: const Size(15, 11),
                      strokeColor: isOpen ? tokens.accent : tokens.text,
                    ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 92),
                      child: Text(
                        activeShape.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: isOpen ? tokens.accent : tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 12,
                      color: isOpen ? tokens.accent : tokens.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          popoverBuilder: (overlayContext, close) => ShapePresetPopover(
            activeShape: activeShape,
            onSelectShape: (preset) =>
                onUpdateNode(morphShapeNode(node, preset)),
            onClose: close,
          ),
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Label',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
        if (activeShape.id == 'polygon')
          _sizeStepper(
            tokens,
            value: payload.polygonSides,
            onDec: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  polygonSides: (payload.polygonSides - 1).clamp(3, 12),
                ),
              ),
            ),
            onInc: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  polygonSides: (payload.polygonSides + 1).clamp(3, 12),
                ),
              ),
            ),
          ),
        if (activeShape.id == 'star')
          _sizeStepper(
            tokens,
            value: payload.starPointCount,
            onDec: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  starPointCount: (payload.starPointCount - 1).clamp(3, 12),
                ),
              ),
            ),
            onInc: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  starPointCount: (payload.starPointCount + 1).clamp(3, 12),
                ),
              ),
            ),
          ),
        _sizeStepper(
          tokens,
          value: payload.strokeWidth.round(),
          onDec: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                strokeWidth: (payload.strokeWidth - 1).clamp(1.0, 24.0),
              ),
            ),
          ),
          onInc: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                strokeWidth: (payload.strokeWidth + 1).clamp(1.0, 24.0),
              ),
            ),
          ),
        ),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-shape-style'),
          icon: LucideIcons.penLine,
          label: styleLabel,
          onTap: () {
            const values = StrokeStyle.values;
            final next =
                values[(values.indexOf(payload.strokeStyle) + 1) %
                    values.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(strokeStyle: next)),
            );
          },
        ),
        if (node.type == NodeType.rectangle ||
            activeShape.supportsCornerRadius) ...[
          const SizedBox(width: 4),
          UiIconButton(
            icon: LucideIcons.square,
            tooltip: 'Corner Radius: ${payload.cornerRadius.round()}px',
            size: UiButtonSize.sm,
            selected: payload.cornerRadius > 0,
            onPressed: () {
              final next = payload.cornerRadius < 6
                  ? 12.0
                  : (payload.cornerRadius < 20 ? 28.0 : 0.0);
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(cornerRadius: next)),
              );
            },
          ),
        ],
        UiIconButton(
          key: const ValueKey('context-bar-shape-pattern'),
          icon: LucideIcons.hash,
          tooltip: 'Pattern Hatch Fill',
          size: UiButtonSize.sm,
          selected: payload.patternFill,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(patternFill: !payload.patternFill),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.layers,
          tooltip: 'Toggle Shadow',
          size: UiButtonSize.sm,
          selected: payload.hasShadow,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(hasShadow: !payload.hasShadow),
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _stickySwatches,
          selected: payload.fill,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: payload.copyWith(fill: c))),
        ),
      ];
    }

    if (payload is DrawingPayload) {
      const styleCycle = <BrushType>[
        BrushType.ink,
        BrushType.gPen,
        BrushType.marker,
        BrushType.highlighter,
        BrushType.pencil,
        BrushType.calligraphy,
        BrushType.watercolor,
      ];
      const opacityCycle = <double>[1.0, 0.75, 0.45, 0.25];
      final currentOpacityPct = (payload.opacity * 100).round();
      return [
        _sizeStepper(
          tokens,
          value: payload.strokeWidth.round(),
          onDec: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                strokeWidth: (payload.strokeWidth - 2).clamp(1.0, 64.0),
              ),
            ),
          ),
          onInc: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                strokeWidth: (payload.strokeWidth + 2).clamp(1.0, 64.0),
              ),
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _accentSwatches,
          selected: payload.strokeColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(strokeColor: c)),
          ),
        ),
        _divider(tokens),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-drawing-brush-style'),
          icon: LucideIcons.penLine,
          label: payload.brushType.displayLabel,
          onTap: () {
            final idx = styleCycle.indexOf(payload.brushType);
            final next = styleCycle[(idx + 1) % styleCycle.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(brushType: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-drawing-smooth'),
          icon: LucideIcons.spline,
          label: 'Smooth',
          selected: payload.isSmoothed,
          onTap: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(isSmoothed: !payload.isSmoothed),
            ),
          ),
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-drawing-opacity'),
          label: '$currentOpacityPct%',
          selected: payload.opacity < 0.99,
          onTap: () {
            var idx = opacityCycle.indexWhere(
              (v) => (v - payload.opacity).abs() < 0.08,
            );
            if (idx < 0) idx = 0;
            final next = opacityCycle[(idx + 1) % opacityCycle.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(opacity: next)),
            );
          },
        ),
      ];
    }

    if (payload is MathNodePayload) {
      if (payload.mode == MathNodeMode.formula) {
        final nextSyntaxLabel = switch (payload.syntax) {
          MathSyntaxFormat.auto => 'Auto',
          MathSyntaxFormat.asciiMath => 'AsciiMath',
          MathSyntaxFormat.latex => 'LaTeX',
        };
        return [
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-math-edit'),
            icon: LucideIcons.pencil,
            label: 'Edit Formula',
            onTap: onPrimaryEdit,
          ),
          const SizedBox(width: 4),
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-math-syntax'),
            icon: LucideIcons.sigma,
            label: nextSyntaxLabel,
            onTap: () {
              const formats = MathSyntaxFormat.values;
              final next =
                  formats[(formats.indexOf(payload.syntax) + 1) %
                      formats.length];
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(syntax: next)),
              );
            },
          ),
          const SizedBox(width: 4),
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-math-eval'),
            icon: LucideIcons.equal,
            label: payload.showEvaluation ? 'Eval On' : 'Eval Off',
            onTap: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  showEvaluation: !payload.showEvaluation,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          UiIconButton(
            key: const ValueKey('context-bar-math-size-dec'),
            icon: LucideIcons.minus,
            tooltip: 'Smaller Formula',
            size: UiButtonSize.sm,
            onPressed: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  fontSize: (payload.fontSize - 2).clamp(12.0, 64.0),
                ),
              ),
            ),
          ),
          UiIconButton(
            key: const ValueKey('context-bar-math-size-inc'),
            icon: LucideIcons.plus,
            tooltip: 'Larger Formula',
            size: UiButtonSize.sm,
            onPressed: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  fontSize: (payload.fontSize + 2).clamp(12.0, 64.0),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-math-mode-workflow'),
            icon: LucideIcons.gitBranch,
            label: 'Workflow',
            onTap: () {
              final nextPayload = payload.copyWith(mode: MathNodeMode.workflow);
              onUpdateNode(
                node.copyWith(
                  width: 230,
                  height: MathNodeEngine.recommendedHeightFor(nextPayload),
                  payload: nextPayload,
                ),
              );
            },
          ),
        ];
      }
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-math-op'),
          icon: LucideIcons.sigma,
          label: '${payload.operation.symbol} ${payload.operation.label}',
          onTap: () {
            const ops = MathNodeOperation.values;
            final next = ops[(ops.indexOf(payload.operation) + 1) % ops.length];
            final nextInputs =
                next == MathNodeOperation.conditional &&
                    payload.inputs.length < 4
                ? [
                    ...payload.inputs,
                    ...List<double>.filled(4 - payload.inputs.length, 0.0),
                  ]
                : payload.inputs;
            final nextPayload = payload.copyWith(
              operation: next,
              inputs: nextInputs,
              hasRun: false,
              clearLastOutput: true,
            );
            onUpdateNode(
              node.copyWith(
                name: next.label,
                height: MathNodeEngine.recommendedHeightFor(nextPayload),
                payload: nextPayload,
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-math-run'),
          icon: LucideIcons.play,
          label: 'Run',
          onTap: () {
            final result = MathNodeEngine.evaluateSingle(
              payload,
              payload.inputs,
            );
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(lastOutput: result, hasRun: true),
              ),
            );
          },
        ),
        if (payload.operation.supportsDynamicInputs) ...[
          const SizedBox(width: 4),
          UiIconButton(
            key: const ValueKey('context-bar-math-add-input'),
            icon: LucideIcons.plus,
            tooltip: 'Add Input',
            size: UiButtonSize.sm,
            onPressed: () {
              if (payload.inputs.length >= 12) return;
              final nextPayload = payload.copyWith(
                inputs: [...payload.inputs, 0.0],
                hasRun: false,
                clearLastOutput: true,
              );
              onUpdateNode(
                node.copyWith(
                  height: MathNodeEngine.recommendedHeightFor(nextPayload),
                  payload: nextPayload,
                ),
              );
            },
          ),
        ],
        if (payload.hasRun)
          UiIconButton(
            icon: LucideIcons.option,
            tooltip: 'Clear Output',
            size: UiButtonSize.sm,
            onPressed: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(hasRun: false, clearLastOutput: true),
              ),
            ),
          ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-math-mode-formula'),
          icon: LucideIcons.squareFunction,
          label: 'Formula',
          onTap: () {
            final nextPayload = payload.copyWith(
              mode: MathNodeMode.formula,
              expression: payload.expression.isNotEmpty
                  ? payload.expression
                  : 'x = (-b +- sqrt(b^2 - 4ac))/(2a)',
            );
            onUpdateNode(
              node.copyWith(width: 340, height: 120, payload: nextPayload),
            );
          },
        ),
      ];
    }

    if (payload is AiFlowNodePayload) {
      const formats = ['stickyNotes', 'document', 'summary'];
      final formatLabel = switch (payload.outputFormat) {
        'document' => 'Doc',
        'summary' => 'Summary',
        _ => 'Stickies',
      };
      return [
        if (onRunAiFlow != null) ...[
          _pillAction(
            tokens,
            icon: LucideIcons.sparkles,
            label: 'Run AI Flow',
            onTap: onRunAiFlow!,
          ),
          const SizedBox(width: 4),
        ],
        _pillAction(
          tokens,
          icon: LucideIcons.logOut,
          label: formatLabel,
          onTap: () {
            final idx = formats.indexOf(payload.outputFormat);
            final next = formats[(idx + 1) % formats.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(outputFormat: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Prompt',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
      ];
    }

    if (payload is StickyStackPayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.files,
          label: 'Spawn Note',
          onTap: onPrimaryEdit,
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _stickySwatches,
          selected: payload.color,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: payload.copyWith(color: c))),
        ),
      ];
    }

    if (payload is PollPayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.chartColumn,
          label: 'Vote / Edit',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.plus,
          tooltip: 'Add Option',
          size: UiButtonSize.sm,
          onPressed: () {
            final idx = payload.options.length + 1;
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  options: [
                    ...payload.options,
                    PollOption(
                      id: 'opt_${DateTime.now().microsecondsSinceEpoch}',
                      label: 'Option $idx',
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        UiIconButton(
          icon: LucideIcons.eyeOff,
          tooltip: 'Toggle Anonymous',
          size: UiButtonSize.sm,
          selected: payload.isAnonymous,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(isAnonymous: !payload.isAnonymous),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.squareCheck,
          tooltip: 'Allow Multiple Choices',
          size: UiButtonSize.sm,
          selected: payload.allowMultiple,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(allowMultiple: !payload.allowMultiple),
            ),
          ),
        ),
      ];
    }

    if (payload is AlignmentScalePayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.slidersHorizontal,
          label: 'Place Marker',
          onTap: onPrimaryEdit,
        ),
        if (payload.markersByUser.isNotEmpty) ...[
          const SizedBox(width: 4),
          UiIconButton(
            icon: LucideIcons.option,
            tooltip: 'Clear Markers',
            size: UiButtonSize.sm,
            onPressed: () => onUpdateNode(
              node.copyWith(payload: payload.copyWith(markersByUser: const {})),
            ),
          ),
        ],
      ];
    }

    if (payload is ChartPayload) {
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-chart-type'),
          icon: LucideIcons.chartBar,
          label: payload.chartType.name.toUpperCase(),
          onTap: () {
            const types = ChartType.values;
            final next =
                types[(types.indexOf(payload.chartType) + 1) % types.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(chartType: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.list,
          tooltip: 'Toggle Legend',
          size: UiButtonSize.sm,
          selected: payload.showLegend,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(showLegend: !payload.showLegend),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.pin,
          tooltip: 'Toggle Values',
          size: UiButtonSize.sm,
          selected: payload.showValues,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(showValues: !payload.showValues),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Chart Data',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
      ];
    }

    if (payload is TablePayload) {
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-table-add-row'),
          icon: LucideIcons.table,
          label: '+ Row',
          onTap: () {
            final newRow = List<String>.filled(
              payload.columns.length,
              '',
              growable: false,
            );
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(rows: [...payload.rows, newRow]),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-table-add-col'),
          icon: LucideIcons.columns3,
          label: '+ Col',
          onTap: () {
            final nextCols = [
              ...payload.columns,
              'Col ${payload.columns.length + 1}',
            ];
            final nextRows = [
              for (final row in payload.rows) [...row, ''],
            ];
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(columns: nextCols, rows: nextRows),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.sigma,
          tooltip: 'Toggle Summary Row',
          size: UiButtonSize.sm,
          selected: payload.showSummaryRow,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                showSummaryRow: !payload.showSummaryRow,
              ),
            ),
          ),
        ),
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Table',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
      ];
    }

    if (payload is TodoListPayload) {
      const filters = ['all', 'active', 'completed'];
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-todo-add'),
          icon: LucideIcons.plus,
          label: '+ Task',
          onTap: () {
            final nextItem = TodoItem(
              id: 'todo_${DateTime.now().microsecondsSinceEpoch}',
              text: 'New task ${payload.items.length + 1}',
            );
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(items: [...payload.items, nextItem]),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          icon: LucideIcons.listFilter,
          label: payload.filterMode.toUpperCase(),
          onTap: () {
            final idx = filters.indexOf(payload.filterMode);
            final next = filters[(idx + 1) % filters.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(filterMode: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit to-do list',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
        UiIconButton(
          icon: LucideIcons.slidersHorizontal,
          tooltip: 'Toggle Progress Bar',
          size: UiButtonSize.sm,
          selected: payload.showProgressBar,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                showProgressBar: !payload.showProgressBar,
              ),
            ),
          ),
        ),
      ];
    }

    if (payload is ColumnPayload) {
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-column-add-card'),
          icon: LucideIcons.plus,
          label: '+ Card',
          onTap: () {
            final card = ColumnCardItem(
              id: 'card_${DateTime.now().microsecondsSinceEpoch}',
              title: 'Task ${payload.cards.length + 1}',
            );
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(cards: [...payload.cards, card]),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: payload.isCollapsed
              ? LucideIcons.chevronsUpDown
              : LucideIcons.chevronDown,
          tooltip: payload.isCollapsed ? 'Expand Column' : 'Collapse Column',
          size: UiButtonSize.sm,
          selected: payload.isCollapsed,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(isCollapsed: !payload.isCollapsed),
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _accentSwatches,
          selected: payload.headerColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(headerColor: c)),
          ),
        ),
      ];
    }

    if (payload is NestedBoardPayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.externalLink,
          label: 'Open Board',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.grid3x3,
          tooltip: 'Toggle Grid Preview',
          size: UiButtonSize.sm,
          selected: payload.showGridPreview,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                showGridPreview: !payload.showGridPreview,
              ),
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _accentSwatches,
          selected: payload.accentColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(accentColor: c)),
          ),
        ),
      ];
    }

    if (payload is TimelinePayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.pencil,
          label: 'Edit Timeline',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-timeline-add'),
          icon: LucideIcons.flag,
          label: '+ Milestone',
          onTap: () {
            final item = TimelineItem(
              id: 'ms_${DateTime.now().microsecondsSinceEpoch}',
              title: 'Milestone ${payload.items.length + 1}',
              startFraction: 0.4,
              endFraction: 0.65,
              lane: payload.items.length % 3,
            );
            onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(items: [...payload.items, item]),
              ),
            );
          },
        ),
      ];
    }

    if (payload is ColorSwatchPayload) {
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-swatch-pick'),
          icon: LucideIcons.pipette,
          label: 'Pick',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        _swatchRow(
          tokens,
          colors: const [
            Color(0xFFF97316),
            Color(0xFF2563EB),
            Color(0xFF10B981),
            Color(0xFFEF4444),
            Color(0xFF8B5CF6),
            Color(0xFFF59E0B),
          ],
          selected: payload.color,
          onPick: (c) {
            onUpdateNode(
              node.copyWith(
                payload: ColorSwatchPayload(
                  label: payload.label,
                  color: c,
                  colorHex: formatSwatchColorHex(c),
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-swatch-copy'),
          icon: LucideIcons.copy,
          label: payload.colorHex,
          onTap: () {
            unawaited(Clipboard.setData(ClipboardData(text: payload.colorHex)));
            showUiToast(context, 'Copied ${payload.colorHex}');
          },
        ),
      ];
    }

    if (payload is SketchCardPayload) {
      const patterns = ['none', 'grid', 'dots'];
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.penTool,
          label: 'Draw',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          icon: LucideIcons.grid3x3,
          label: payload.cardPattern.toUpperCase(),
          onTap: () {
            final idx = patterns.indexOf(payload.cardPattern);
            final next = patterns[(idx + 1) % patterns.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(cardPattern: next)),
            );
          },
        ),
      ];
    }

    if (payload is VectorPathPayload) {
      final hasFill = payload.fill.a > 0.01;
      return [
        _sizeStepper(
          tokens,
          value: payload.strokeWidth.round(),
          onDec: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                strokeWidth: (payload.strokeWidth - 1).clamp(1.0, 48.0),
              ),
            ),
          ),
          onInc: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                strokeWidth: (payload.strokeWidth + 1).clamp(1.0, 48.0),
              ),
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _accentSwatches,
          selected: payload.stroke,
          onPick: (c) =>
              onUpdateNode(node.copyWith(payload: payload.copyWith(stroke: c))),
        ),
        _divider(tokens),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-vector-closed'),
          icon: LucideIcons.spline,
          label: payload.isClosed ? 'Closed' : 'Open',
          selected: payload.isClosed,
          onTap: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(isClosed: !payload.isClosed),
            ),
          ),
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-vector-fill'),
          label: hasFill ? 'Filled' : 'No Fill',
          selected: hasFill,
          onTap: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                fill: hasFill
                    ? Colors.transparent
                    : payload.stroke.withValues(alpha: 0.16),
              ),
            ),
          ),
        ),
      ];
    }

    if (payload is ImagePayload) {
      const fitModes = <({String mode, String label})>[
        (mode: 'cover', label: 'Cover'),
        (mode: 'contain', label: 'Contain'),
        (mode: 'fill', label: 'Fill'),
        (mode: 'fitWidth', label: 'Fit W'),
        (mode: 'fitHeight', label: 'Fit H'),
      ];
      final currentIndex = fitModes.indexWhere(
        (entry) => entry.mode == payload.fit,
      );
      final activeIndex = currentIndex >= 0 ? currentIndex : 0;
      final currentLabel = fitModes[activeIndex].label;
      final hasCrop =
          payload.cropX != 0.0 ||
          payload.cropY != 0.0 ||
          payload.cropWidth != 1.0 ||
          payload.cropHeight != 1.0;
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-image-fit'),
          icon: LucideIcons.rectangleHorizontal,
          label: currentLabel,
          onTap: () {
            final nextMode = fitModes[(activeIndex + 1) % fitModes.length].mode;
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(fit: nextMode)),
            );
          },
        ),
        const SizedBox(width: 4),
        Icon(LucideIcons.droplet, size: 13, color: tokens.accent),
        const SizedBox(width: 4),
        SizedBox(
          width: 72,
          child: UiSlider(
            key: const ValueKey('context-bar-image-opacity-slider'),
            value: node.opacity.clamp(0.05, 1.0),
            min: 0.05,
            max: 1.0,
            onChanged: (value) => onUpdateNode(node.copyWith(opacity: value)),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '${(node.opacity * 100).round()}%',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-image-crop'),
          icon: LucideIcons.crop,
          label: 'Crop',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        ..._buildUniversalDescriptionControls(
          tokens,
          toggleKey: const ValueKey('context-bar-image-description'),
          placementKey: const ValueKey(
            'context-bar-image-description-placement',
          ),
        ),
        if (hasCrop) ...[
          const SizedBox(width: 4),
          UiIconButton(
            key: const ValueKey('context-bar-image-reset-crop'),
            icon: LucideIcons.rotateCcw,
            tooltip: 'Reset Crop',
            size: UiButtonSize.sm,
            onPressed: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(
                  cropX: 0.0,
                  cropY: 0.0,
                  cropWidth: 1.0,
                  cropHeight: 1.0,
                ),
              ),
            ),
          ),
        ],
      ];
    }

    if (payload is AnnotatedImagePayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.pin,
          label: 'Annotate',
          onTap: onPrimaryEdit,
        ),
      ];
    }

    if (payload is Model3DPayload) {
      final isWireframe = payload.geometryMode == Model3DGeometryMode.wireframe;
      return [
        UiIconButton(
          key: const ValueKey('context-bar-model3d-rotate'),
          icon: LucideIcons.refreshCw,
          tooltip: 'Toggle Auto-Rotate',
          size: UiButtonSize.sm,
          selected: payload.autoRotate,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(autoRotate: !payload.autoRotate),
            ),
          ),
        ),
        UiIconButton(
          key: const ValueKey('context-bar-model3d-wireframe'),
          icon: LucideIcons.grid3x3,
          tooltip: 'Toggle Wireframe',
          size: UiButtonSize.sm,
          selected: isWireframe,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                geometryMode: isWireframe
                    ? Model3DGeometryMode.none
                    : Model3DGeometryMode.wireframe,
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          icon: LucideIcons.package,
          label: 'Open Studio',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        ..._buildUniversalDescriptionControls(
          tokens,
          toggleKey: const ValueKey('context-bar-media-description'),
          placementKey: const ValueKey(
            'context-bar-media-description-placement',
          ),
        ),
      ];
    }

    if (payload is MapPayload) {
      const styles = ['street', 'satellite', 'terrain'];
      final currentStyle = styles.contains(payload.mapStyle)
          ? payload.mapStyle
          : 'street';
      return [
        _sizeStepper(
          tokens,
          value: payload.zoomLevel.round(),
          onDec: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                zoomLevel: (payload.zoomLevel - 1).clamp(1.0, 19.0),
              ),
            ),
          ),
          onInc: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                zoomLevel: (payload.zoomLevel + 1).clamp(1.0, 19.0),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-map-style'),
          icon: LucideIcons.layers,
          label: currentStyle[0].toUpperCase() + currentStyle.substring(1),
          onTap: () {
            final next =
                styles[(styles.indexOf(currentStyle) + 1) % styles.length];
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(mapStyle: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          icon: LucideIcons.map,
          label: 'Open Map',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        UiIconButton(
          key: const ValueKey('context-bar-map-description'),
          icon: LucideIcons.fileText,
          tooltip: payload.showDescription
              ? 'Hide Description'
              : 'Add Description',
          size: UiButtonSize.sm,
          selected: payload.showDescription,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                showDescription: !payload.showDescription,
              ),
            ),
          ),
        ),
      ];
    }

    if (payload is DocumentPayload) {
      final linkedNoteId = NotesCanvasBridge.extractLinkedNoteIdFromNode(node);
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.fileText,
          label: 'Edit Doc',
          onTap: onPrimaryEdit,
        ),
        if (linkedNoteId != null && onOpenLinkedNote != null) ...[
          const SizedBox(width: 4),
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-document-open-note'),
            icon: LucideIcons.bookOpen,
            label: 'Open in Notes Vault',
            onTap: onOpenLinkedNote!,
          ),
        ],
        const SizedBox(width: 4),
        UiIconButton(
          key: const ValueKey('context-bar-document-export-pdf'),
          icon: LucideIcons.download,
          tooltip: 'Export PDF',
          size: UiButtonSize.sm,
          onPressed: onExportDocument,
        ),
        UiIconButton(
          key: const ValueKey('context-bar-document-page-settings'),
          icon: LucideIcons.rectangleHorizontal,
          tooltip: 'Page & Template',
          size: UiButtonSize.sm,
          onPressed: onDocumentPageSettings,
        ),
      ];
    }

    if (payload is FilePayload) {
      final isPdf = payload.fileExtension.toUpperCase() == 'PDF';
      final isExpanded = node.height >= 180.0;
      return [
        if (isPdf && !payload.isPinned) ...[
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-file-inline-pdf'),
            icon: isExpanded ? LucideIcons.minimize2 : LucideIcons.fileText,
            label: isExpanded ? 'Collapse PDF' : 'Inline PDF',
            onTap: () => onUpdateNode(
              node.copyWith(
                width: isExpanded
                    ? 240.0
                    : (node.width < 360 ? 360.0 : node.width),
                height: isExpanded
                    ? 70.0
                    : (node.height < 440 ? 440.0 : node.height),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
        UiIconButton(
          key: const ValueKey('context-bar-file-pin'),
          icon: LucideIcons.pin,
          tooltip: payload.isPinned
              ? 'Unpin File Card'
              : 'Pin File Card (Always Open & Fixed)',
          size: UiButtonSize.sm,
          selected: payload.isPinned,
          onPressed: () {
            final nextPinned = !payload.isPinned;
            onUpdateNode(
              node.copyWith(
                width: nextPinned && isPdf && node.width < 360.0
                    ? 360.0
                    : node.width,
                height: nextPinned && isPdf && node.height < 440.0
                    ? 440.0
                    : node.height,
                payload: payload.copyWith(isPinned: nextPinned),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        if (onEditUrl != null) ...[
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-file-edit-url'),
            icon: LucideIcons.link,
            label: 'Set URL',
            onTap: onEditUrl!,
          ),
          const SizedBox(width: 4),
        ],
        _pillAction(
          tokens,
          icon: LucideIcons.eye,
          label: 'Preview File',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        ..._buildUniversalDescriptionControls(
          tokens,
          toggleKey: const ValueKey('context-bar-media-description'),
          placementKey: const ValueKey(
            'context-bar-media-description-placement',
          ),
        ),
      ];
    }

    if (payload is LinkPayload) {
      final isMediaLink =
          isDirectVideoUrl(payload.url) ||
          isDirectAudioUrl(payload.url) ||
          payload.mediaType == 'video' ||
          payload.mediaType == 'audio';
      return [
        if (onToggleMediaViewMode != null) ...[
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-media-view-mode'),
            icon: LucideIcons.globe,
            label: 'Live Web',
            selected: false,
            onTap: onToggleMediaViewMode!,
          ),
          const SizedBox(width: 4),
        ],
        if (onEditUrl != null) ...[
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-link-edit-url'),
            icon: LucideIcons.pencil,
            label: 'Edit Link',
            onTap: onEditUrl!,
          ),
          const SizedBox(width: 4),
        ],
        _pillAction(
          tokens,
          icon: LucideIcons.externalLink,
          label: 'Open Link',
          onTap: onPrimaryEdit,
        ),
        if (isMediaLink) ...[
          const SizedBox(width: 4),
          UiIconButton(
            key: const ValueKey('context-bar-link-loop'),
            icon: LucideIcons.repeat,
            tooltip: payload.isLooping ? 'Disable Loop' : 'Loop Media',
            size: UiButtonSize.sm,
            selected: payload.isLooping,
            onPressed: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(isLooping: !payload.isLooping),
              ),
            ),
          ),
        ],
        const SizedBox(width: 4),
        ..._buildUniversalDescriptionControls(
          tokens,
          toggleKey: const ValueKey('context-bar-media-description'),
          placementKey: const ValueKey(
            'context-bar-media-description-placement',
          ),
        ),
      ];
    }

    if (payload is VideoPayload) {
      final hasVideo =
          (payload.videoPath?.trim().isNotEmpty ?? false) ||
          (payload.videoUrl?.trim().isNotEmpty ?? false) ||
          (payload.storagePath?.trim().isNotEmpty ?? false) ||
          (payload.videoArtifactReference?.trim().isNotEmpty ?? false);
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-video-choose'),
          icon: LucideIcons.folderOpen,
          label: hasVideo ? 'Replace Video' : 'Choose Video',
          onTap: onUploadUniversalFile ?? onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        UiIconButton(
          key: const ValueKey('context-bar-video-loop'),
          icon: LucideIcons.repeat,
          tooltip: payload.isLooping ? 'Disable Loop' : 'Loop Video',
          size: UiButtonSize.sm,
          selected: payload.isLooping,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(isLooping: !payload.isLooping),
            ),
          ),
        ),
        const SizedBox(width: 4),
        ..._buildUniversalDescriptionControls(
          tokens,
          toggleKey: const ValueKey('context-bar-video-description'),
          placementKey: const ValueKey(
            'context-bar-video-description-placement',
          ),
        ),
      ];
    }

    if (payload is AudioPayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.audioWaveform,
          label: 'Play Audio',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        UiIconButton(
          key: const ValueKey('context-bar-audio-loop'),
          icon: LucideIcons.repeat,
          tooltip: 'Toggle Loop',
          size: UiButtonSize.sm,
          selected: payload.isLooping,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(isLooping: !payload.isLooping),
            ),
          ),
        ),
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-audio-speed'),
          icon: LucideIcons.gauge,
          label: '${payload.playbackSpeed}x',
          onTap: () {
            final next = payload.playbackSpeed < 1.2
                ? 1.25
                : (payload.playbackSpeed < 1.5
                      ? 1.5
                      : (payload.playbackSpeed < 2.0 ? 2.0 : 1.0));
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(playbackSpeed: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        ..._buildUniversalDescriptionControls(
          tokens,
          toggleKey: const ValueKey('context-bar-media-description'),
          placementKey: const ValueKey(
            'context-bar-media-description-placement',
          ),
        ),
      ];
    }

    if (payload is EmbedPayload) {
      return [
        if (onToggleMediaViewMode != null) ...[
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-media-view-mode'),
            icon: LucideIcons.bookmark,
            label: 'Bookmark Card',
            selected: false,
            onTap: onToggleMediaViewMode!,
          ),
          const SizedBox(width: 4),
        ],
        if (onEditUrl != null) ...[
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-embed-edit-url'),
            icon: LucideIcons.pencil,
            label: 'Edit URL',
            onTap: onEditUrl!,
          ),
          const SizedBox(width: 4),
        ],
        _pillAction(
          tokens,
          icon: LucideIcons.play,
          label: 'Open Embed',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        ..._buildUniversalDescriptionControls(
          tokens,
          toggleKey: const ValueKey('context-bar-media-description'),
          placementKey: const ValueKey(
            'context-bar-media-description-placement',
          ),
        ),
      ];
    }

    if (payload is ComponentPayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.box,
          label: 'Edit Component',
          onTap: onPrimaryEdit,
        ),
        if (payload.isMaster && onCreateComponentInstance != null)
          _pillAction(
            tokens,
            icon: LucideIcons.copy,
            label: 'Create instance',
            onTap: onCreateComponentInstance!,
          ),
        if (!payload.isMaster && onGoToMainComponent != null)
          _pillAction(
            tokens,
            icon: LucideIcons.externalLink,
            label: 'Go to main component',
            onTap: onGoToMainComponent!,
          ),
        if (payload.isMaster)
          _pillAction(
            tokens,
            icon: LucideIcons.code,
            label: 'Ready for dev',
            selected: payload.readyForDev,
            onTap: () => onUpdateNode(
              node.copyWith(
                payload: payload.copyWith(readyForDev: !payload.readyForDev),
              ),
            ),
          ),
      ];
    }

    if (payload is Matrix2x2Payload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.pencil,
          label: 'Edit Matrix',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.arrowLeftRight,
          tooltip: 'Swap X/Y Axes',
          size: UiButtonSize.sm,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                xAxisLabel: payload.yAxisLabel,
                yAxisLabel: payload.xAxisLabel,
              ),
            ),
          ),
        ),
      ];
    }

    if (payload is MermaidPayload) {
      final isLR = RegExp(
        r'\b(flowchart|graph)\s+LR\b',
      ).hasMatch(payload.source);
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.pencil,
          label: 'Edit Diagram',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        _pillAction(
          tokens,
          icon: LucideIcons.arrowLeftRight,
          label: isLR ? 'LR' : 'TD',
          onTap: () {
            final updatedSource = isLR
                ? payload.source.replaceFirst(
                    RegExp(r'\b(flowchart|graph)\s+LR\b'),
                    'flowchart TD',
                  )
                : payload.source.replaceFirst(
                    RegExp(r'\b(flowchart|graph)\s+(TD|TB)\b'),
                    'flowchart LR',
                  );
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(source: updatedSource)),
            );
          },
        ),
      ];
    }

    if (payload is DrawingPaperPayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.paintbrush,
          label: 'Focus Studio',
          onTap: onPrimaryEdit,
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.grid3x3,
          tooltip: 'Toggle Grid',
          size: UiButtonSize.sm,
          selected: payload.showGrid,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(showGrid: !payload.showGrid),
            ),
          ),
        ),
      ];
    }

    if (payload is MindMapNodePayload) {
      return [
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Edit Topic',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
        UiIconButton(
          icon: payload.collapsed
              ? LucideIcons.chevronsUpDown
              : LucideIcons.chevronDown,
          tooltip: payload.collapsed ? 'Expand Branch' : 'Collapse Branch',
          size: UiButtonSize.sm,
          selected: payload.collapsed,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(collapsed: !payload.collapsed),
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _accentSwatches,
          selected: payload.branchColor,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(branchColor: c)),
          ),
        ),
      ];
    }

    if (payload is MindMapPayload) {
      return [
        _pillAction(
          tokens,
          icon: LucideIcons.gitBranch,
          label: 'Edit Mind Map',
          onTap: onPrimaryEdit,
        ),
      ];
    }

    if (payload is FramePayload) {
      final activePreset = FramePresetsCatalog.findById(payload.presetId);
      final layoutLabel = switch (payload.layoutDirection) {
        AutoLayoutDirection.horizontal => 'Row',
        AutoLayoutDirection.vertical => 'Col',
        AutoLayoutDirection.none => 'Free',
      };
      return [
        _pillAction(
          tokens,
          key: const ValueKey('context-bar-frame-preset'),
          icon: LucideIcons.laptop,
          label: activePreset != null ? activePreset.name : 'Choose Preset',
          onTap: () {
            showUiDialog(
              context: context,
              builder: (ctx) => FramePresetDialog(
                currentPreset: activePreset,
                isLandscape: payload.isLandscape,
                onSelectPreset: (preset, isLandscape) {
                  final newW = preset.getWidth(isLandscape);
                  final newH = preset.getHeight(isLandscape);
                  onUpdateNode(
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
        ),
        const SizedBox(width: 4),
        UiIconButton(
          key: const ValueKey('context-bar-frame-orientation'),
          icon: payload.isLandscape
              ? LucideIcons.smartphone
              : LucideIcons.smartphone,
          tooltip: payload.isLandscape
              ? 'Switch to Portrait'
              : 'Switch to Landscape',
          size: UiButtonSize.sm,
          onPressed: () {
            final nextLandscape = !payload.isLandscape;
            onUpdateNode(
              node.copyWith(
                width: node.height,
                height: node.width,
                payload: payload.copyWith(isLandscape: nextLandscape),
              ),
            );
          },
        ),
        UiIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Rename Frame',
          size: UiButtonSize.sm,
          onPressed: onPrimaryEdit,
        ),
        if (onPresentFrame != null) ...[
          const SizedBox(width: 4),
          _pillAction(
            tokens,
            key: const ValueKey('context-bar-frame-present'),
            icon: LucideIcons.play,
            label: 'Present',
            onTap: onPresentFrame!,
          ),
        ],
        _pillAction(
          tokens,
          icon: LucideIcons.layoutGrid,
          label: layoutLabel,
          onTap: () {
            final next = switch (payload.layoutDirection) {
              AutoLayoutDirection.none => AutoLayoutDirection.horizontal,
              AutoLayoutDirection.horizontal => AutoLayoutDirection.vertical,
              AutoLayoutDirection.vertical => AutoLayoutDirection.none,
            };
            onUpdateNode(
              node.copyWith(payload: payload.copyWith(layoutDirection: next)),
            );
          },
        ),
        const SizedBox(width: 4),
        UiIconButton(
          icon: LucideIcons.crop,
          tooltip: 'Clip Content',
          size: UiButtonSize.sm,
          selected: payload.clipContent,
          onPressed: () => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(clipContent: !payload.clipContent),
            ),
          ),
        ),
        _divider(tokens),
        _swatchRow(
          tokens,
          colors: _stickySwatches,
          selected: payload.background,
          onPick: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(background: c)),
          ),
        ),
      ];
    }

    return const [];
  }
}

class _InlineToolbarUrlInput extends StatefulWidget {
  final String nodeId;
  final String? initialUrl;
  final ValueChanged<String> onSubmit;

  const _InlineToolbarUrlInput({
    required this.nodeId,
    required this.initialUrl,
    required this.onSubmit,
  });

  @override
  State<_InlineToolbarUrlInput> createState() => _InlineToolbarUrlInputState();
}

class _InlineToolbarUrlInputState extends State<_InlineToolbarUrlInput> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialUrl ?? '',
  );
  final FocusNode _focusNode = FocusNode();

  @override
  void didUpdateWidget(covariant _InlineToolbarUrlInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nodeChanged = oldWidget.nodeId != widget.nodeId;
    final urlChanged = oldWidget.initialUrl != widget.initialUrl;
    if (nodeChanged || (urlChanged && !_focusNode.hasFocus)) {
      final nextText = widget.initialUrl ?? '';
      if (_controller.text != nextText) {
        _controller.text = nextText;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    widget.onSubmit(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 156,
          child: UiTextField(
            key: const ValueKey('context-bar-media-url-input'),
            controller: _controller,
            focusNode: _focusNode,
            hint: 'Paste URL...',
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(width: 2),
        UiIconButton(
          key: const ValueKey('context-bar-media-url-submit'),
          icon: LucideIcons.cornerDownLeft,
          tooltip: 'Apply URL',
          size: UiButtonSize.sm,
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// Floating context settings bar anchored above a selected bound [CanvasEdge].
class CanvasEdgeContextToolbar extends StatelessWidget {
  final CanvasEdge edge;
  final bool readOnly;
  final ValueChanged<CanvasEdge> onUpdateEdge;
  final VoidCallback onEditLabel;
  final VoidCallback onDelete;

  const CanvasEdgeContextToolbar({
    required this.edge,
    required this.readOnly,
    required this.onUpdateEdge,
    required this.onEditLabel,
    required this.onDelete,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final routingLabel = switch (edge.routing) {
      ConnectorRouting.straight => 'Straight',
      ConnectorRouting.orthogonal => 'Elbow',
      ConnectorRouting.curved => 'Curved',
    };
    final styleLabel = switch (edge.strokeStyle) {
      StrokeStyle.solid => 'Solid',
      StrokeStyle.dashed => 'Dashed',
      StrokeStyle.dotted => 'Dotted',
      StrokeStyle.draw => 'Draw',
    };

    return Material(
      color: Colors.transparent,
      child: Container(
        key: ValueKey('canvas-edge-context-bar-${edge.id}'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
          boxShadow: AppShadows.dock(tokens, dark: isDark),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!readOnly) ...[
                _EdgeToolbarPill(
                  key: const ValueKey('edge-bar-routing'),
                  icon: LucideIcons.chartBar,
                  label: routingLabel,
                  onTap: () {
                    const values = ConnectorRouting.values;
                    final next =
                        values[(values.indexOf(edge.routing) + 1) %
                            values.length];
                    onUpdateEdge(edge.copyWith(routing: next));
                  },
                ),
                const SizedBox(width: 4),
                _EdgeToolbarPill(
                  key: const ValueKey('edge-bar-style'),
                  icon: LucideIcons.penLine,
                  label: styleLabel,
                  onTap: () {
                    const values = StrokeStyle.values;
                    final next =
                        values[(values.indexOf(edge.strokeStyle) + 1) %
                            values.length];
                    onUpdateEdge(edge.copyWith(strokeStyle: next));
                  },
                ),
                const SizedBox(width: 4),
                UiIconButton(
                  key: const ValueKey('edge-bar-start-marker'),
                  icon: LucideIcons.chevronLeft,
                  iconWidget: LineMarkerGlyph(
                    marker: edge.startMarker,
                    isStart: true,
                  ),
                  tooltip: 'Start Head: ${edge.startMarker.name}',
                  size: UiButtonSize.sm,
                  selected: edge.startMarker != LineMarker.none,
                  onPressed: () {
                    const values = LineMarker.values;
                    final next =
                        values[(values.indexOf(edge.startMarker) + 1) %
                            values.length];
                    onUpdateEdge(edge.copyWith(startMarker: next));
                  },
                ),
                UiIconButton(
                  key: const ValueKey('edge-bar-end-marker'),
                  icon: LucideIcons.chevronRight,
                  iconWidget: LineMarkerGlyph(
                    marker: edge.endMarker,
                    isStart: false,
                  ),
                  tooltip: 'End Head: ${edge.endMarker.name}',
                  size: UiButtonSize.sm,
                  selected: edge.endMarker != LineMarker.none,
                  onPressed: () {
                    const values = LineMarker.values;
                    final next =
                        values[(values.indexOf(edge.endMarker) + 1) %
                            values.length];
                    onUpdateEdge(edge.copyWith(endMarker: next));
                  },
                ),
                UiIconButton(
                  key: const ValueKey('edge-bar-swap'),
                  icon: LucideIcons.arrowLeftRight,
                  tooltip: 'Flip Direction',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    onUpdateEdge(
                      edge.copyWith(
                        sourceNodeId: edge.targetNodeId,
                        sourceAnchor: edge.targetAnchor,
                        sourceNormalizedAnchor: edge.targetNormalizedAnchor,
                        sourcePoint: edge.targetPoint,
                        targetNodeId: edge.sourceNodeId,
                        targetAnchor: edge.sourceAnchor,
                        targetNormalizedAnchor: edge.sourceNormalizedAnchor,
                        targetPoint: edge.sourcePoint,
                        waypoints: edge.waypoints.reversed.toList(
                          growable: false,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 4),
                UiIconButton(
                  icon: LucideIcons.minus,
                  tooltip: 'Decrease Stroke',
                  size: UiButtonSize.sm,
                  onPressed: () => onUpdateEdge(
                    edge.copyWith(
                      strokeWidth: (edge.strokeWidth - 1).clamp(1.0, 24.0),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '${edge.strokeWidth.round()}',
                    style: AppTypography.mono(
                      context,
                      color: tokens.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                UiIconButton(
                  icon: LucideIcons.plus,
                  tooltip: 'Increase Stroke',
                  size: UiButtonSize.sm,
                  onPressed: () => onUpdateEdge(
                    edge.copyWith(
                      strokeWidth: (edge.strokeWidth + 1).clamp(1.0, 24.0),
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 18,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: tokens.panelBorder,
                ),
                for (final c in CanvasObjectContextToolbar._accentSwatches)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: GestureDetector(
                      onTap: () => onUpdateEdge(edge.copyWith(strokeColor: c)),
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: edge.strokeColor.toARGB32() == c.toARGB32()
                                ? tokens.accent
                                : tokens.panelBorder,
                            width: edge.strokeColor.toARGB32() == c.toARGB32()
                                ? 2.0
                                : 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
                Container(
                  width: 1,
                  height: 18,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: tokens.panelBorder,
                ),
                UiIconButton(
                  key: const ValueKey('edge-bar-label'),
                  icon: LucideIcons.pencil,
                  tooltip: edge.label?.isNotEmpty == true
                      ? 'Edit Label'
                      : 'Add Label',
                  size: UiButtonSize.sm,
                  onPressed: onEditLabel,
                ),
                UiIconButton(
                  key: const ValueKey('edge-bar-delete'),
                  icon: LucideIcons.trash2,
                  tooltip: 'Delete Connector',
                  size: UiButtonSize.sm,
                  color: tokens.danger,
                  onPressed: onDelete,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EdgeToolbarPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _EdgeToolbarPill({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: tokens.textMuted),
            const SizedBox(width: 5),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Crisp directional glyph representing any [LineMarker] endpoint cap.
class LineMarkerGlyph extends StatelessWidget {
  final LineMarker marker;
  final bool isStart;

  const LineMarkerGlyph({
    super.key,
    required this.marker,
    required this.isStart,
  });

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? context.appTokens.text;
    return SizedBox(
      width: 16,
      height: 16,
      child: CustomPaint(
        painter: _LineMarkerGlyphPainter(
          marker: marker,
          isStart: isStart,
          color: color,
        ),
      ),
    );
  }
}

class _LineMarkerGlyphPainter extends CustomPainter {
  final LineMarker marker;
  final bool isStart;
  final Color color;

  const _LineMarkerGlyphPainter({
    required this.marker,
    required this.isStart,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final midY = size.height / 2;
    if (isStart) {
      // Mirror horizontally around center so every glyph faces outward left.
      canvas.save();
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }

    switch (marker) {
      case LineMarker.none:
        canvas.drawLine(Offset(2.5, midY), Offset(13.5, midY), strokePaint);
        break;
      case LineMarker.arrow:
        canvas.drawLine(Offset(2.5, midY), Offset(13.0, midY), strokePaint);
        final head = Path()
          ..moveTo(9.0, midY - 3.6)
          ..lineTo(13.5, midY)
          ..lineTo(9.0, midY + 3.6);
        canvas.drawPath(head, strokePaint);
        break;
      case LineMarker.circle:
        canvas.drawLine(Offset(2.5, midY), Offset(9.5, midY), strokePaint);
        canvas.drawCircle(Offset(11.3, midY), 2.7, fillPaint);
        break;
      case LineMarker.diamond:
        canvas.drawLine(Offset(2.5, midY), Offset(8.5, midY), strokePaint);
        final diamond = Path()
          ..moveTo(14.0, midY)
          ..lineTo(11.0, midY - 3.1)
          ..lineTo(8.0, midY)
          ..lineTo(11.0, midY + 3.1)
          ..close();
        canvas.drawPath(diamond, fillPaint);
        break;
      case LineMarker.square:
        canvas.drawLine(Offset(2.5, midY), Offset(9.0, midY), strokePaint);
        canvas.drawRect(Rect.fromLTWH(8.6, midY - 2.6, 5.2, 5.2), fillPaint);
        break;
    }

    if (isStart) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _LineMarkerGlyphPainter oldDelegate) {
    return oldDelegate.marker != marker ||
        oldDelegate.isStart != isStart ||
        oldDelegate.color != color;
  }
}
