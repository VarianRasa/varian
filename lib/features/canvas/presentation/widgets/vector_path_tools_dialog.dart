import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';

import '../../../../app/responsive.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/vector_path_payload.dart';

enum VectorPathToolAction {
  insertAnchor,
  removeAnchor,
  splitContour,
  joinContours,
  booleanUnion,
  booleanIntersect,
  booleanDifference,
  booleanXor,
}

class VectorPathToolTarget {
  final int subpathIndex;
  final int pointIndex;
  final int secondSubpathIndex;

  const VectorPathToolTarget({
    this.subpathIndex = 0,
    this.pointIndex = 0,
    this.secondSubpathIndex = 1,
  });
}

class VectorPathToolsDialog extends StatefulWidget {
  final VectorPathPayload payload;
  final bool hasBooleanTarget;
  final int? initialSubpathIndex;
  final int? initialPointIndex;
  final ValueChanged<VectorPathToolTarget>? onTargetSelected;

  const VectorPathToolsDialog({
    super.key,
    required this.payload,
    required this.hasBooleanTarget,
    this.initialSubpathIndex,
    this.initialPointIndex,
    this.onTargetSelected,
  });

  @override
  State<VectorPathToolsDialog> createState() => _VectorPathToolsDialogState();
}

class _VectorPathToolsDialogState extends State<VectorPathToolsDialog> {
  late int _subpathIndex;
  late int _pointIndex;
  late int _secondSubpathIndex;
  late bool _hasExplicitAnchor;

  List<List<BezierPoint>> get _contours => widget.payload.allSubpaths;
  List<bool> get _closedFlags => widget.payload.allSubpathClosed;

  @override
  void initState() {
    super.initState();
    final contours = _contours;
    if (contours.isEmpty) {
      _subpathIndex = 0;
      _pointIndex = 0;
      _secondSubpathIndex = 1;
      _hasExplicitAnchor = false;
    } else {
      final rawSubpath = widget.initialSubpathIndex ?? 0;
      _subpathIndex = rawSubpath.clamp(0, contours.length - 1);
      final contour = contours[_subpathIndex];
      _hasExplicitAnchor = widget.initialPointIndex != null;
      if (contour.isEmpty) {
        _pointIndex = 0;
      } else {
        final rawPoint = widget.initialPointIndex ?? (contour.length - 1);
        _pointIndex = rawPoint.clamp(0, contour.length - 1);
      }
      _secondSubpathIndex = contours.length >= 2
          ? (_subpathIndex == 0 ? 1 : 0)
          : 1;
    }
  }

  void _selectSubpath(int nextSubpath) {
    final contours = _contours;
    if (contours.isEmpty) return;
    final clampedSubpath = nextSubpath.clamp(0, contours.length - 1);
    final contour = contours[clampedSubpath];
    setState(() {
      _subpathIndex = clampedSubpath;
      _pointIndex = contour.isEmpty
          ? 0
          : _pointIndex.clamp(0, contour.length - 1);
      if (contours.length >= 2 && _secondSubpathIndex == _subpathIndex) {
        _secondSubpathIndex = (_subpathIndex + 1) % contours.length;
      }
    });
  }

  void _selectPoint(int nextPoint) {
    final contours = _contours;
    if (contours.isEmpty) return;
    final contour = contours[_subpathIndex];
    if (contour.isEmpty) return;
    setState(() {
      _pointIndex = nextPoint.clamp(0, contour.length - 1);
      _hasExplicitAnchor = true;
    });
  }

  void _selectSecondSubpath(int nextSecond) {
    final contours = _contours;
    if (contours.length < 2) return;
    final clamped = nextSecond.clamp(0, contours.length - 1);
    if (clamped == _subpathIndex) return;
    setState(() {
      _secondSubpathIndex = clamped;
    });
  }

  void _dispatchAction(
    BuildContext dialogContext,
    VectorPathToolAction action,
  ) {
    widget.onTargetSelected?.call(
      VectorPathToolTarget(
        subpathIndex: _subpathIndex,
        pointIndex: _pointIndex,
        secondSubpathIndex: _secondSubpathIndex,
      ),
    );
    Navigator.of(dialogContext).pop(action);
  }

  @override
  Widget build(BuildContext context) {
    final contours = _contours;
    final hasContours = contours.isNotEmpty;
    final activeContour = hasContours
        ? contours[_subpathIndex]
        : const <BezierPoint>[];
    final activeClosed = hasContours
        ? (_subpathIndex < _closedFlags.length
              ? _closedFlags[_subpathIndex]
              : widget.payload.isClosed)
        : widget.payload.isClosed;
    final canRemove = activeContour.length > (activeClosed ? 3 : 2);
    final canSplit =
        activeContour.length >= 3 &&
        (!_hasExplicitAnchor ||
            (_pointIndex > 0 && _pointIndex < activeContour.length - 1));
    final canJoin = contours.length >= 2;
    final maxWidth = AppResponsive.dialogWidth(context, preferred: 460);
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 560);
    final insertSubtitle = _hasExplicitAnchor && activeContour.length >= 2
        ? 'Split segment after anchor #${_pointIndex + 1} without changing its visible curve.'
        : 'Split the first segment without changing its visible curve.';
    final removeTitle = _hasExplicitAnchor && activeContour.isNotEmpty
        ? 'Remove anchor #${_pointIndex + 1}'
        : 'Remove last anchor';
    final removeSubtitle = _hasExplicitAnchor && activeContour.isNotEmpty
        ? 'Remove anchor #${_pointIndex + 1} from contour #${_subpathIndex + 1}.'
        : 'Remove the last safe anchor from this contour.';
    final splitSubtitle = _hasExplicitAnchor && activeContour.length >= 3
        ? 'Split contour #${_subpathIndex + 1} at anchor #${_pointIndex + 1}.'
        : 'Split the active contour into two editable open contours.';
    final joinTitle = contours.length > 2
        ? 'Join contours #${_subpathIndex + 1} and #${_secondSubpathIndex + 1}'
        : 'Join first two contours';

    return UiDialog(
      semanticsLabel: 'Vector path tools',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: 'Vector path tools',
                icon: LucideIcons.chartBar,
                closeTooltip: 'Close vector path tools',
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              const SizedBox(height: AppSpacing.md),
              if (hasContours) ...[
                _buildTargetSelector(
                  context,
                  contours: contours,
                  activeContour: activeContour,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    _actionTile(
                      dialogContext,
                      VectorPathToolAction.insertAnchor,
                      LucideIcons.circlePlus,
                      'Insert midpoint anchor',
                      insertSubtitle,
                    ),
                    _actionTile(
                      dialogContext,
                      VectorPathToolAction.removeAnchor,
                      LucideIcons.circleMinus,
                      removeTitle,
                      removeSubtitle,
                      enabled: canRemove,
                    ),
                    _actionTile(
                      dialogContext,
                      VectorPathToolAction.splitContour,
                      LucideIcons.gitBranch,
                      'Split contour',
                      splitSubtitle,
                      enabled: canSplit,
                    ),
                    _actionTile(
                      dialogContext,
                      VectorPathToolAction.joinContours,
                      LucideIcons.gitMerge,
                      joinTitle,
                      'Join two contours into one editable path.',
                      enabled: canJoin,
                    ),
                    if (widget.hasBooleanTarget) ...[
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        child: Text(
                          'Boolean with the other selected vector',
                          style: Theme.of(context).textTheme.bodyMedium!
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      _actionTile(
                        dialogContext,
                        VectorPathToolAction.booleanUnion,
                        LucideIcons.gitMerge,
                        'Union',
                        'Combine the selected vector areas.',
                      ),
                      _actionTile(
                        dialogContext,
                        VectorPathToolAction.booleanIntersect,
                        LucideIcons.grip,
                        'Intersect',
                        'Keep only the overlapping area.',
                      ),
                      _actionTile(
                        dialogContext,
                        VectorPathToolAction.booleanDifference,
                        LucideIcons.scissors,
                        'Subtract',
                        'Subtract the other vector from this one.',
                      ),
                      _actionTile(
                        dialogContext,
                        VectorPathToolAction.booleanXor,
                        LucideIcons.inbox,
                        'Exclude overlap',
                        'Keep non-overlapping areas from both vectors.',
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTargetSelector(
    BuildContext context, {
    required List<List<BezierPoint>> contours,
    required List<BezierPoint> activeContour,
  }) {
    final tokens = context.appTokens;
    final labelStyle = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted);
    final valueStyle = Theme.of(
      context,
    ).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w600);

    return UiSurface(
      color: tokens.panelElevated,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (contours.length > 1)
            Row(
              children: [
                Text('Contour', style: labelStyle),
                const Spacer(),
                UiButton(
                  key: const Key('vector-tools-subpath-prev'),
                  variant: UiButtonVariant.ghost,
                  onPressed: _subpathIndex > 0
                      ? () => _selectSubpath(_subpathIndex - 1)
                      : null,
                  child: const Icon(LucideIcons.chevronLeft, size: 14),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: Text(
                    '${_subpathIndex + 1} / ${contours.length}',
                    key: const Key('vector-tools-subpath-value'),
                    style: valueStyle,
                  ),
                ),
                UiButton(
                  key: const Key('vector-tools-subpath-next'),
                  variant: UiButtonVariant.ghost,
                  onPressed: _subpathIndex < contours.length - 1
                      ? () => _selectSubpath(_subpathIndex + 1)
                      : null,
                  child: const Icon(LucideIcons.chevronRight, size: 14),
                ),
              ],
            ),
          if (activeContour.isNotEmpty)
            Row(
              children: [
                Text('Anchor', style: labelStyle),
                const Spacer(),
                UiButton(
                  key: const Key('vector-tools-anchor-prev'),
                  variant: UiButtonVariant.ghost,
                  onPressed: _pointIndex > 0
                      ? () => _selectPoint(_pointIndex - 1)
                      : null,
                  child: const Icon(LucideIcons.chevronLeft, size: 14),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: Text(
                    '${_pointIndex + 1} / ${activeContour.length}',
                    key: const Key('vector-tools-anchor-value'),
                    style: valueStyle,
                  ),
                ),
                UiButton(
                  key: const Key('vector-tools-anchor-next'),
                  variant: UiButtonVariant.ghost,
                  onPressed: _pointIndex < activeContour.length - 1
                      ? () => _selectPoint(_pointIndex + 1)
                      : null,
                  child: const Icon(LucideIcons.chevronRight, size: 14),
                ),
              ],
            ),
          if (contours.length > 2)
            Row(
              children: [
                Text('Join with contour', style: labelStyle),
                const Spacer(),
                UiButton(
                  key: const Key('vector-tools-join-prev'),
                  variant: UiButtonVariant.ghost,
                  onPressed: () {
                    for (var i = _secondSubpathIndex - 1; i >= 0; i--) {
                      if (i != _subpathIndex) {
                        _selectSecondSubpath(i);
                        break;
                      }
                    }
                  },
                  child: const Icon(LucideIcons.chevronLeft, size: 14),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: Text(
                    '#${_secondSubpathIndex + 1}',
                    key: const Key('vector-tools-join-value'),
                    style: valueStyle,
                  ),
                ),
                UiButton(
                  key: const Key('vector-tools-join-next'),
                  variant: UiButtonVariant.ghost,
                  onPressed: () {
                    for (
                      var i = _secondSubpathIndex + 1;
                      i < contours.length;
                      i++
                    ) {
                      if (i != _subpathIndex) {
                        _selectSecondSubpath(i);
                        break;
                      }
                    }
                  },
                  child: const Icon(LucideIcons.chevronRight, size: 14),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _actionTile(
    BuildContext dialogContext,
    VectorPathToolAction action,
    IconData icon,
    String title,
    String subtitle, {
    bool enabled = true,
  }) {
    final tokens = dialogContext.appTokens;
    return UiSurface(
      color: tokens.panelElevated,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      child: UiButton(
        onPressed: enabled
            ? () => _dispatchAction(dialogContext, action)
            : null,
        variant: UiButtonVariant.ghost,
        mainAxisSize: MainAxisSize.max,
        prefix: Icon(icon),
        child: Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tooltip(
                message: title,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Tooltip(
                message: subtitle,
                child: Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    dialogContext,
                  ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
