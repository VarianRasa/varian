import 'dart:async';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/canvas/utils/color_swatch_utils.dart';

/// Inspector sections for interactive, workshop, diagram, and utility node
/// payloads so every canvas tool can be edited both directly on-canvas and
/// from the Inspector panel.
class ExtendedNodeInspectorSection extends StatelessWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onUpdateNode;
  final List<CanvasNode> nodes;
  final List<ViewportBookmark> bookmarks;
  final bool readOnly;

  const ExtendedNodeInspectorSection({
    super.key,
    required this.node,
    required this.onUpdateNode,
    this.nodes = const [],
    this.bookmarks = const [],
    this.readOnly = false,
  });

  static const _pastelColors = <Color>[
    Color(0xFFFEF08A),
    Color(0xFFDBEAFE),
    Color(0xFFDCFCE7),
    Color(0xFFFCE7F3),
    Color(0xFFFED7AA),
    Color(0xFFE9D5FF),
    Color(0xFFFFFFFF),
    Color(0xFF1E293B),
  ];

  static const _accentColors = <Color>[
    Color(0xFF2563EB),
    Color(0xFF0D9488),
    Color(0xFF7C3AED),
    Color(0xFFF97316),
    Color(0xFFDC2626),
    Color(0xFF16A34A),
    Color(0xFF0F172A),
  ];

  @override
  Widget build(BuildContext context) {
    final payload = node.payload;
    if (payload is FlipCardPayload) {
      return _buildFlipCard(context, payload);
    }
    if (payload is StickyStackPayload) {
      return _buildStickyStack(context, payload);
    }
    if (payload is CodeBlockPayload) {
      return _buildCodeBlock(context, payload);
    }
    if (payload is ActionButtonPayload) {
      return _buildActionButton(context, payload);
    }
    if (payload is Matrix2x2Payload) {
      return _buildMatrix2x2(context, payload);
    }
    if (payload is TimelinePayload) {
      return _buildTimeline(context, payload);
    }
    if (payload is TodoListPayload ||
        payload is TablePayload ||
        payload is ColumnPayload ||
        payload is NestedBoardPayload) {
      return const SizedBox.shrink();
    }
    if (payload is PollPayload) {
      return _buildPoll(context, payload);
    }
    if (payload is AlignmentScalePayload) {
      return _buildAlignmentScale(context, payload);
    }
    if (payload is AiFlowNodePayload) {
      return _buildAiFlow(context, payload);
    }
    if (payload is MindMapPayload) {
      return _buildMindMap(context, payload);
    }
    if (payload is MindMapNodePayload) {
      return _buildMindMapNode(context, payload);
    }
    if (payload is ColorSwatchPayload) {
      return _buildColorSwatch(context, payload);
    }
    if (payload is MermaidPayload) {
      return _buildMermaid(context, payload);
    }
    if (payload is DrawingPaperPayload) {
      return _buildDrawingPaper(context, payload);
    }
    return const SizedBox.shrink();
  }

  Widget _sectionHeader(BuildContext context, String title) {
    final tokens = context.appTokens;
    return Text(
      title,
      style: TextStyle(
        color: tokens.textMuted,
        fontSize: AppTypography.metadataSize,
        fontWeight: FontWeight.bold,
        letterSpacing: AppTypography.inspectorSectionLabelTracking,
      ),
    );
  }

  Widget _fieldLabel(BuildContext context, String label) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _colorRow(
    BuildContext context, {
    required List<Color> palette,
    required Color selected,
    required ValueChanged<Color> onSelected,
  }) {
    final tokens = context.appTokens;
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final color in palette)
          UiPressable(
            onTap: readOnly ? null : () => onSelected(color),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.toARGB32() == selected.toARGB32()
                      ? tokens.accent
                      : tokens.panelBorder,
                  width: color.toARGB32() == selected.toARGB32() ? 2.0 : 1.0,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFlipCard(BuildContext context, FlipCardPayload payload) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _sectionHeader(context, 'FLIP CARD')),
            Text(
              payload.isFlipped ? 'Showing Back' : 'Showing Front',
              style: TextStyle(
                color: tokens.accent,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            UiButton(
              onPressed: readOnly
                  ? null
                  : () => onUpdateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          isFlipped: !payload.isFlipped,
                        ),
                      ),
                    ),
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.arrowLeftRight, size: 14),
              child: Text(payload.isFlipped ? 'Flip to Front' : 'Flip to Back'),
            ),
            UiButton(
              onPressed: readOnly
                  ? null
                  : () => onUpdateNode(
                      node.copyWith(
                        payload: payload.copyWith(
                          frontText: payload.backText,
                          backText: payload.frontText,
                          frontColor: payload.backColor,
                          backColor: payload.frontColor,
                        ),
                      ),
                    ),
              variant: UiButtonVariant.outline,
              prefix: const Icon(LucideIcons.arrowLeftRight, size: 14),
              child: const Text('Swap Sides'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _fieldLabel(context, 'Front Text'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-flipcard-front-${node.id}'),
          value: payload.frontText,
          maxLines: 3,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(frontText: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Front Color'),
        _colorRow(
          context,
          palette: _pastelColors,
          selected: payload.frontColor,
          onSelected: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(frontColor: c)),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _fieldLabel(context, 'Back Text'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-flipcard-back-${node.id}'),
          value: payload.backText,
          maxLines: 3,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(backText: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Back Color'),
        _colorRow(
          context,
          palette: _pastelColors,
          selected: payload.backColor,
          onSelected: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(backColor: c)),
          ),
        ),
      ],
    );
  }

  Widget _buildStickyStack(BuildContext context, StickyStackPayload payload) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'STICKY STACK'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Stack Label'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-stickystack-label-${node.id}'),
          value: payload.label,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(label: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Note Color'),
        _colorRow(
          context,
          palette: _pastelColors,
          selected: payload.color,
          onSelected: (c) =>
              onUpdateNode(node.copyWith(payload: payload.copyWith(color: c))),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                'Notes spawned: ${payload.spawnCount}',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (payload.spawnCount > 0)
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: readOnly
                    ? null
                    : () => onUpdateNode(
                        node.copyWith(payload: payload.copyWith(spawnCount: 0)),
                      ),
                child: const Text('Reset'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCodeBlock(BuildContext context, CodeBlockPayload payload) {
    const languages = <String, String>{
      'Dart': 'dart',
      'TypeScript': 'typescript',
      'JavaScript': 'javascript',
      'Python': 'python',
      'JSON': 'json',
      'SQL': 'sql',
      'HTML': 'html',
      'CSS': 'css',
      'Bash': 'bash',
    };
    final currentLang = languages.containsValue(payload.language)
        ? payload.language
        : 'dart';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'CODE BLOCK'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Title'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-code-title-${node.id}'),
          value: payload.title,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(title: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Language'),
        UiSelect<String>(
          items: languages,
          value: currentLang,
          onChanged: (lang) {
            if (!readOnly && lang != null) {
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(language: lang)),
              );
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        UiSwitch(
          label: const Text('Show line numbers'),
          value: payload.showLineNumbers,
          onChange: readOnly
              ? null
              : (v) => onUpdateNode(
                  node.copyWith(payload: payload.copyWith(showLineNumbers: v)),
                ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _fieldLabel(context, 'Code'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-code-body-${node.id}'),
          value: payload.code,
          maxLines: 6,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(code: value)),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton(BuildContext context, ActionButtonPayload payload) {
    final actionItems = <String, CanvasActionButtonType>{
      'Frame': CanvasActionButtonType.jumpToFrame,
      'Bookmark': CanvasActionButtonType.jumpToBookmark,
      'Command': CanvasActionButtonType.runCommand,
      'Open URL': CanvasActionButtonType.openUrl,
    };
    final inSequence = payload.additionalActions.isNotEmpty;
    final targetError = _actionTargetError(payload, inSequence: inSequence);
    final targetLabel = switch (payload.actionType) {
      CanvasActionButtonType.jumpToFrame => 'Destination frame',
      CanvasActionButtonType.jumpToBookmark => 'Viewport bookmark',
      CanvasActionButtonType.runCommand => 'Canvas command',
      CanvasActionButtonType.openUrl => 'Web address',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'ACTION BUTTON'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Button Label'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-action-label-${node.id}'),
          value: payload.label,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(label: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Action Type'),
        UiSelect<CanvasActionButtonType>(
          key: ValueKey('inspector-action-type-${node.id}'),
          items: actionItems,
          value: payload.actionType,
          enabled: !readOnly,
          onChanged: (t) {
            if (!readOnly && t != null) {
              onUpdateNode(
                node.copyWith(
                  payload: payload.copyWith(actionType: t, targetId: null),
                ),
              );
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, targetLabel),
        _buildActionTargetControl(
          payload,
          key: ValueKey('inspector-action-target-${node.id}'),
          inSequence: inSequence,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(targetId: value)),
          ),
        ),
        if (targetError != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            targetError,
            key: ValueKey('inspector-action-target-error-${node.id}'),
            style: TextStyle(
              color: context.appTokens.danger,
              fontSize: AppTypography.metadataSize,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Double-click the button on canvas or use Run in its toolbar to preview this action.',
          style: TextStyle(
            color: context.appTokens.textMuted,
            fontSize: AppTypography.metadataSize,
          ),
        ),
        if (payload.additionalActions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          _sectionHeader(context, 'ACTION SEQUENCE'),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Steps run in order. Sequences stop when a target is unavailable.',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (var index = 0; index < payload.additionalActions.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _buildActionButtonStep(context, payload, index),
            ),
        ],
        UiButton(
          key: ValueKey('inspector-action-add-step-${node.id}'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          onPressed:
              readOnly ||
                  payload.additionalActions.length >=
                      ActionButtonPayload.maxActionCount - 1
              ? null
              : () => onUpdateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      additionalActions: [
                        ...payload.additionalActions,
                        const ActionButtonStep(),
                      ],
                    ),
                  ),
                ),
          prefix: const Icon(LucideIcons.plus, size: 14),
          child: Text(
            payload.additionalActions.length >=
                    ActionButtonPayload.maxActionCount - 1
                ? 'Maximum ${ActionButtonPayload.maxActionCount} actions'
                : 'Add action step',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Accent Color'),
        _colorRow(
          context,
          palette: _accentColors,
          selected: payload.accentColor,
          onSelected: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(accentColor: c)),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtonStep(
    BuildContext context,
    ActionButtonPayload payload,
    int index,
  ) {
    final step = payload.additionalActions[index];
    final stepPayload = payload.copyWith(
      actionType: step.actionType,
      targetId: step.targetId,
    );
    final actionItems = <String, CanvasActionButtonType>{
      'Frame': CanvasActionButtonType.jumpToFrame,
      'Bookmark': CanvasActionButtonType.jumpToBookmark,
      'Command': CanvasActionButtonType.runCommand,
      'Open URL': CanvasActionButtonType.openUrl,
    };
    final targetError = _actionTargetError(stepPayload, inSequence: true);
    final actions = [...payload.additionalActions];

    void updateStep(ActionButtonStep updatedStep) {
      actions[index] = updatedStep;
      onUpdateNode(
        node.copyWith(payload: payload.copyWith(additionalActions: actions)),
      );
    }

    final tokens = context.appTokens;
    return Container(
      key: ValueKey('inspector-action-step-${node.id}-$index'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Step ${index + 2}',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.labelSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              UiIconButton(
                tooltip: 'Move action up',
                icon: LucideIcons.chevronUp,
                size: UiButtonSize.sm,
                onPressed: readOnly || index == 0
                    ? null
                    : () {
                        final current = actions.removeAt(index);
                        actions.insert(index - 1, current);
                        onUpdateNode(
                          node.copyWith(
                            payload: payload.copyWith(
                              additionalActions: actions,
                            ),
                          ),
                        );
                      },
              ),
              UiIconButton(
                tooltip: 'Move action down',
                icon: LucideIcons.chevronDown,
                size: UiButtonSize.sm,
                onPressed: readOnly || index == actions.length - 1
                    ? null
                    : () {
                        final current = actions.removeAt(index);
                        actions.insert(index + 1, current);
                        onUpdateNode(
                          node.copyWith(
                            payload: payload.copyWith(
                              additionalActions: actions,
                            ),
                          ),
                        );
                      },
              ),
              UiIconButton(
                tooltip: 'Remove action',
                icon: LucideIcons.trash2,
                size: UiButtonSize.sm,
                onPressed: readOnly
                    ? null
                    : () {
                        actions.removeAt(index);
                        onUpdateNode(
                          node.copyWith(
                            payload: payload.copyWith(
                              additionalActions: actions,
                            ),
                          ),
                        );
                      },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          UiSelect<CanvasActionButtonType>(
            key: ValueKey('inspector-action-step-type-${node.id}-$index'),
            items: actionItems,
            value: step.actionType,
            enabled: !readOnly,
            onChanged: (type) {
              if (!readOnly && type != null) {
                updateStep(step.copyWith(actionType: type, targetId: null));
              }
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          _buildActionTargetControl(
            stepPayload,
            key: ValueKey('inspector-action-step-target-${node.id}-$index'),
            inSequence: true,
            onChanged: (targetId) =>
                updateStep(step.copyWith(targetId: targetId)),
          ),
          if (targetError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              targetError,
              style: TextStyle(
                color: tokens.danger,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionTargetControl(
    ActionButtonPayload payload, {
    required Key key,
    required ValueChanged<String?> onChanged,
    bool inSequence = false,
  }) {
    if (payload.actionType == CanvasActionButtonType.openUrl) {
      return _SyncedTextField(
        fieldKey: key,
        value: payload.targetId ?? '',
        hint: 'https://example.com',
        keyboardType: TextInputType.url,
        readOnly: readOnly,
        onChanged: (value) => onChanged(value.trim().isEmpty ? null : value),
      );
    }
    return UiSelect<String>(
      key: key,
      items: _actionTargetItems(payload, inSequence: inSequence),
      value: payload.targetId,
      hint: 'Choose a target',
      enabled: !readOnly,
      onChanged: (value) {
        if (!readOnly && value != null) onChanged(value);
      },
    );
  }

  Map<String, String> _actionTargetItems(
    ActionButtonPayload payload, {
    bool inSequence = false,
  }) {
    final options = <(String label, String id)>[];
    switch (payload.actionType) {
      case CanvasActionButtonType.jumpToFrame:
        for (final frame in nodes.where(
          (candidate) =>
              candidate.type == NodeType.frame && candidate.id != node.id,
        )) {
          final frameName = frame.name?.trim();
          options.add((
            frameName == null || frameName.isEmpty
                ? 'Untitled frame'
                : frameName,
            frame.id,
          ));
        }
      case CanvasActionButtonType.jumpToBookmark:
        for (final bookmark in bookmarks) {
          options.add((bookmark.name, bookmark.id));
        }
      case CanvasActionButtonType.runCommand:
        final commands = CanvasCommandCatalog.core(
          readOnly: readOnly,
          canUndo: true,
          canRedo: true,
          hasSelection: false,
        );
        for (final command in commands) {
          if (!command.enabled ||
              command.id.startsWith('selection.') ||
              command.id == 'history.undo' ||
              command.id == 'history.redo' ||
              (inSequence &&
                  !CanvasCommandCatalog.actionSequenceSafeCommandIds.contains(
                    command.id,
                  ))) {
            continue;
          }
          options.add((command.title, command.id));
        }
        for (final tool in CanvasTool.values) {
          if (readOnly && tool != CanvasTool.select) continue;
          final title = tool.name
              .replaceAllMapped(
                RegExp(r'([a-z])([A-Z])'),
                (match) => '${match.group(1)} ${match.group(2)}',
              )
              .replaceAll('_', ' ');
          options.add(('Use $title tool', 'tool.${tool.name}'));
        }
      case CanvasActionButtonType.openUrl:
        break;
    }

    final targetId = payload.targetId?.trim();
    if (targetId != null &&
        targetId.isNotEmpty &&
        !options.any((option) => option.$2 == targetId)) {
      options.add(('Saved target ($targetId)', targetId));
    }

    final items = <String, String>{};
    for (final option in options) {
      var label = option.$1;
      if (items.containsKey(label)) label = '$label · ${option.$2}';
      items[label] = option.$2;
    }
    return items;
  }

  String? _actionTargetError(
    ActionButtonPayload payload, {
    bool inSequence = false,
  }) {
    final targetId = payload.targetId?.trim();
    if (targetId == null || targetId.isEmpty) return 'Choose a target first.';
    switch (payload.actionType) {
      case CanvasActionButtonType.jumpToFrame:
        final target = nodes
            .where((candidate) => candidate.id == targetId)
            .firstOrNull;
        if (target?.type != NodeType.frame) {
          return 'The selected frame is no longer available.';
        }
      case CanvasActionButtonType.jumpToBookmark:
        if (!bookmarks.any((bookmark) => bookmark.id == targetId)) {
          return 'The selected bookmark is no longer available.';
        }
      case CanvasActionButtonType.runCommand:
        final commands = CanvasCommandCatalog.core(
          readOnly: readOnly,
          canUndo: true,
          canRedo: true,
          hasSelection: false,
        );
        final isKnownCommand = commands.any(
          (command) =>
              command.id == targetId &&
              command.enabled &&
              !command.id.startsWith('selection.') &&
              command.id != 'history.undo' &&
              command.id != 'history.redo' &&
              (!inSequence ||
                  CanvasCommandCatalog.actionSequenceSafeCommandIds.contains(
                    command.id,
                  )),
        );
        final isKnownTool = CanvasTool.values.any(
          (tool) =>
              targetId == 'tool.${tool.name}' &&
              (!readOnly || tool == CanvasTool.select),
        );
        if (!isKnownCommand && !isKnownTool) {
          return 'Choose a supported canvas command.';
        }
      case CanvasActionButtonType.openUrl:
        try {
          normalizeLinkUrl(targetId);
        } on LinkUrlValidationException catch (error) {
          return error.message;
        }
    }
    return null;
  }

  Widget _buildMatrix2x2(BuildContext context, Matrix2x2Payload payload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, '2×2 MATRIX'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Title'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-matrix-title-${node.id}'),
          value: payload.title,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(title: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'X-Axis Label'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-matrix-x-${node.id}'),
          value: payload.xAxisLabel,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(xAxisLabel: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Y-Axis Label'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-matrix-y-${node.id}'),
          value: payload.yAxisLabel,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(yAxisLabel: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (int i = 0; i < payload.quadrantLabels.length; i++) ...[
          _fieldLabel(context, 'Quadrant ${i + 1}'),
          _SyncedTextField(
            fieldKey: ValueKey('inspector-matrix-q$i-${node.id}'),
            value: payload.quadrantLabels[i],
            readOnly: readOnly,
            onChanged: (value) {
              final next = List<String>.from(payload.quadrantLabels);
              next[i] = value;
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(quadrantLabels: next)),
              );
            },
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      ],
    );
  }

  Widget _buildTimeline(BuildContext context, TimelinePayload payload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'TIMELINE'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Title'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-timeline-title-${node.id}'),
          value: payload.title,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(title: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Periods (comma-separated)'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-timeline-periods-${node.id}'),
          value: payload.periodLabels.join(', '),
          readOnly: readOnly,
          onChanged: (value) {
            final parsed = value
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();
            if (parsed.isNotEmpty) {
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(periodLabels: parsed)),
              );
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _fieldLabel(context, 'Items (${payload.items.length})'),
            ),
            UiIconButton(
              icon: LucideIcons.plus,
              tooltip: 'Add timeline item',
              size: UiButtonSize.sm,
              onPressed: readOnly
                  ? null
                  : () {
                      final next = List<TimelineItem>.from(payload.items)
                        ..add(
                          TimelineItem(
                            id: 'tl-${DateTime.now().microsecondsSinceEpoch}',
                            title: 'Milestone ${payload.items.length + 1}',
                            startFraction: 0.2,
                            endFraction: 0.5,
                            lane: payload.items.length % 3,
                            color:
                                _accentColors[payload.items.length %
                                    _accentColors.length],
                          ),
                        );
                      onUpdateNode(
                        node.copyWith(payload: payload.copyWith(items: next)),
                      );
                    },
            ),
          ],
        ),
        for (int i = 0; i < payload.items.length; i++) ...[
          Row(
            children: [
              Expanded(
                child: _SyncedTextField(
                  fieldKey: ValueKey(
                    'inspector-timeline-item-${payload.items[i].id}',
                  ),
                  value: payload.items[i].title,
                  readOnly: readOnly,
                  onChanged: (value) {
                    final next = List<TimelineItem>.from(payload.items);
                    next[i] = next[i].copyWith(title: value);
                    onUpdateNode(
                      node.copyWith(payload: payload.copyWith(items: next)),
                    );
                  },
                ),
              ),
              UiIconButton(
                icon: LucideIcons.x,
                tooltip: 'Remove item',
                size: UiButtonSize.sm,
                onPressed: readOnly
                    ? null
                    : () {
                        final next = List<TimelineItem>.from(payload.items)
                          ..removeAt(i);
                        onUpdateNode(
                          node.copyWith(payload: payload.copyWith(items: next)),
                        );
                      },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      ],
    );
  }

  Widget _buildPoll(BuildContext context, PollPayload payload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'LIVE POLL'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Question'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-poll-question-${node.id}'),
          value: payload.question,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(question: value)),
          ),
        ),
        UiSwitch(
          label: const Text('Anonymous voting'),
          value: payload.isAnonymous,
          onChange: readOnly
              ? null
              : (v) => onUpdateNode(
                  node.copyWith(payload: payload.copyWith(isAnonymous: v)),
                ),
        ),
        UiSwitch(
          label: const Text('Allow multiple choices'),
          value: payload.allowMultiple,
          onChange: readOnly
              ? null
              : (v) => onUpdateNode(
                  node.copyWith(payload: payload.copyWith(allowMultiple: v)),
                ),
        ),
        Row(
          children: [
            Expanded(child: _fieldLabel(context, 'Options')),
            UiIconButton(
              icon: LucideIcons.plus,
              tooltip: 'Add option',
              size: UiButtonSize.sm,
              onPressed: readOnly
                  ? null
                  : () {
                      final next = List<PollOption>.from(payload.options)
                        ..add(
                          PollOption(
                            id: 'opt-${DateTime.now().microsecondsSinceEpoch}',
                            label: 'Option ${payload.options.length + 1}',
                          ),
                        );
                      onUpdateNode(
                        node.copyWith(payload: payload.copyWith(options: next)),
                      );
                    },
            ),
          ],
        ),
        for (int i = 0; i < payload.options.length; i++) ...[
          Row(
            children: [
              Expanded(
                child: _SyncedTextField(
                  fieldKey: ValueKey(
                    'inspector-poll-opt-${payload.options[i].id}',
                  ),
                  value: payload.options[i].label,
                  readOnly: readOnly,
                  onChanged: (value) {
                    final next = List<PollOption>.from(payload.options);
                    next[i] = next[i].copyWith(label: value);
                    onUpdateNode(
                      node.copyWith(payload: payload.copyWith(options: next)),
                    );
                  },
                ),
              ),
              if (payload.options.length > 2)
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Remove option',
                  size: UiButtonSize.sm,
                  onPressed: readOnly
                      ? null
                      : () {
                          final next = List<PollOption>.from(payload.options)
                            ..removeAt(i);
                          onUpdateNode(
                            node.copyWith(
                              payload: payload.copyWith(options: next),
                            ),
                          );
                        },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        if (payload.options.any((opt) => opt.voterIds.isNotEmpty)) ...[
          const SizedBox(height: AppSpacing.xs),
          UiButton(
            size: UiButtonSize.sm,
            variant: UiButtonVariant.outline,
            onPressed: readOnly
                ? null
                : () {
                    final cleared = payload.options
                        .map((o) => o.copyWith(voterIds: const []))
                        .toList();
                    onUpdateNode(
                      node.copyWith(
                        payload: payload.copyWith(options: cleared),
                      ),
                    );
                  },
            child: const Text('Reset Votes'),
          ),
        ],
      ],
    );
  }

  Widget _buildAlignmentScale(
    BuildContext context,
    AlignmentScalePayload payload,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'ALIGNMENT SCALE'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Prompt'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-scale-prompt-${node.id}'),
          value: payload.prompt,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(prompt: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Left Label'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-scale-min-${node.id}'),
          value: payload.minLabel,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(minLabel: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Right Label'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-scale-max-${node.id}'),
          value: payload.maxLabel,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(maxLabel: value)),
          ),
        ),
        if (payload.markersByUser.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          UiButton(
            size: UiButtonSize.sm,
            variant: UiButtonVariant.outline,
            onPressed: readOnly
                ? null
                : () => onUpdateNode(
                    node.copyWith(
                      payload: payload.copyWith(markersByUser: const {}),
                    ),
                  ),
            child: Text('Clear ${payload.markersByUser.length} Markers'),
          ),
        ],
      ],
    );
  }

  Widget _buildAiFlow(BuildContext context, AiFlowNodePayload payload) {
    final tokens = context.appTokens;
    const formats = <String, String>{
      'Sticky Notes': 'stickyNotes',
      'Document': 'document',
      'Summary': 'summary',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'AI FLOW NODE'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Title'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-aiflow-title-${node.id}'),
          value: payload.title,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(title: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Output Format'),
        UiSelect<String>(
          items: formats,
          value: formats.containsValue(payload.outputFormat)
              ? payload.outputFormat
              : 'stickyNotes',
          onChanged: (fmt) {
            if (!readOnly && fmt != null) {
              onUpdateNode(
                node.copyWith(payload: payload.copyWith(outputFormat: fmt)),
              );
            }
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Prompt'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-aiflow-prompt-${node.id}'),
          value: payload.prompt,
          maxLines: 4,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(prompt: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Status: ${payload.status.toUpperCase()}',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildMindMap(BuildContext context, MindMapPayload payload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'MIND MAP'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Topic Text'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-mindmap-text-${node.id}'),
          value: payload.text,
          maxLines: 2,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(text: value)),
          ),
        ),
      ],
    );
  }

  Widget _buildMindMapNode(BuildContext context, MindMapNodePayload payload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'MIND MAP NODE'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Topic Text'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-mindmapnode-text-${node.id}'),
          value: payload.text,
          maxLines: 2,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(text: value)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Branch Color'),
        _colorRow(
          context,
          palette: _accentColors,
          selected: payload.branchColor,
          onSelected: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(branchColor: c)),
          ),
        ),
        UiSwitch(
          label: const Text('Collapse children'),
          value: payload.collapsed,
          onChange: readOnly
              ? null
              : (v) => onUpdateNode(
                  node.copyWith(payload: payload.copyWith(collapsed: v)),
                ),
        ),
      ],
    );
  }

  Widget _buildColorSwatch(BuildContext context, ColorSwatchPayload payload) {
    final tokens = context.appTokens;
    void applyColor(Color c) {
      onUpdateNode(
        node.copyWith(
          payload: ColorSwatchPayload(
            label: payload.label,
            color: c,
            colorHex: formatSwatchColorHex(c),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'COLOR SWATCH'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Label'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-swatch-label-${node.id}'),
          value: payload.label,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(
              payload: ColorSwatchPayload(
                label: value,
                color: payload.color,
                colorHex: payload.colorHex,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'HEX Color'),
        Row(
          children: [
            Tooltip(
              message: readOnly ? payload.colorHex : 'Open color picker',
              child: InkWell(
                key: ValueKey('inspector-swatch-picker-${node.id}'),
                borderRadius: BorderRadius.circular(AppRadius.control),
                onTap: readOnly
                    ? null
                    : () => unawaited(
                        showUiDialog<void>(
                          context: context,
                          builder: (dialogContext) => ColorPickerDialog(
                            dialogContext: dialogContext,
                            dialogLabel: 'Color Swatch Picker',
                            title: 'Color Swatch',
                            currentColor: payload.color,
                            onColorChanged: applyColor,
                          ),
                        ),
                      ),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: payload.color,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: tokens.panelBorder),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: _SyncedTextField(
                fieldKey: ValueKey('inspector-swatch-hex-${node.id}'),
                value: payload.colorHex,
                readOnly: readOnly,
                onChanged: (value) {
                  final parsed = parseSwatchColorHex(value);
                  if (parsed == null) return;
                  applyColor(parsed);
                },
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiIconButton(
              key: ValueKey('inspector-swatch-copy-${node.id}'),
              icon: LucideIcons.copy,
              tooltip: 'Copy HEX',
              size: UiButtonSize.sm,
              onPressed: () {
                unawaited(
                  Clipboard.setData(ClipboardData(text: payload.colorHex)),
                );
                showUiToast(context, 'Copied ${payload.colorHex}');
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Presets'),
        _colorRow(
          context,
          palette: [..._accentColors, ..._pastelColors],
          selected: payload.color,
          onSelected: applyColor,
        ),
      ],
    );
  }

  Widget _buildMermaid(BuildContext context, MermaidPayload payload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'MERMAID DIAGRAM'),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Source (${payload.diagramType})'),
        _SyncedTextField(
          fieldKey: ValueKey('inspector-mermaid-source-${node.id}'),
          value: payload.source,
          maxLines: 6,
          readOnly: readOnly,
          onChanged: (value) => onUpdateNode(
            node.copyWith(
              payload: payload.copyWith(
                source: value,
                sourceRevision: payload.sourceRevision + 1,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDrawingPaper(BuildContext context, DrawingPaperPayload payload) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'DRAWING PAPER'),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${payload.presetName} · ${payload.pixelWidth.toInt()}×${payload.pixelHeight.toInt()} · ${payload.dpi.toInt()} DPI',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _fieldLabel(context, 'Paper Background'),
        _colorRow(
          context,
          palette: _pastelColors,
          selected: payload.paperColor,
          onSelected: (c) => onUpdateNode(
            node.copyWith(payload: payload.copyWith(paperColor: c)),
          ),
        ),
        UiSwitch(
          label: const Text('Show Grid'),
          value: payload.showGrid,
          onChange: readOnly
              ? null
              : (v) => onUpdateNode(
                  node.copyWith(payload: payload.copyWith(showGrid: v)),
                ),
        ),
        UiSwitch(
          label: const Text('Show Manga Bleed'),
          value: payload.showMangaBleed,
          onChange: readOnly
              ? null
              : (v) => onUpdateNode(
                  node.copyWith(payload: payload.copyWith(showMangaBleed: v)),
                ),
        ),
      ],
    );
  }
}

class _SyncedTextField extends StatefulWidget {
  final Key fieldKey;
  final String value;
  final String? hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool readOnly;
  final ValueChanged<String> onChanged;

  const _SyncedTextField({
    required this.fieldKey,
    required this.value,
    this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.readOnly = false,
    required this.onChanged,
  });

  @override
  State<_SyncedTextField> createState() => _SyncedTextFieldState();
}

class _SyncedTextFieldState extends State<_SyncedTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant _SyncedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiTextField(
    key: widget.fieldKey,
    controller: _controller,
    hint: widget.hint,
    maxLines: widget.maxLines,
    keyboardType: widget.keyboardType,
    readOnly: widget.readOnly,
    onChanged: widget.onChanged,
  );
}
