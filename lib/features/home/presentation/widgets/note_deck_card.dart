import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

/// A note presented in the "stacked paper collage" deck language of
/// [SpaceDeckCard], but with its own character: ruled paper layers that
/// straighten and lift on hover, a serif excerpt of the note body, and a
/// quiet date line instead of a canvas preview.
class NoteDeckCard extends StatefulWidget {
  const NoteDeckCard({super.key, required this.note, required this.onTap});

  final WorkspaceNote note;
  final VoidCallback onTap;

  @override
  State<NoteDeckCard> createState() => _NoteDeckCardState();
}

class _NoteDeckCardState extends State<NoteDeckCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final note = widget.note;
    final seed = note.id.hashCode;
    final lifted = _hovered || _focused;
    final isDaily =
        note.dailyNoteDate != null && note.dailyNoteDate!.isNotEmpty;
    final copy = CreativeStudioLocalizations.of(context);
    final excerpt = _excerptOf(note.markdownContent);
    final title = note.title.trim().isEmpty
        ? copy.homeUntitledNoteLabel
        : note.title;
    final bodyText = excerpt.isNotEmpty
        ? excerpt
        : note.hasMarkdownContent
        ? copy.homeBlankNoteExcerpt
        : copy.homeNoteBodyUnavailableExcerpt;
    final details = [
      title,
      _formatDate(note.updatedAt),
      if (isDaily) 'Daily · ${note.dailyNoteDate}',
    ].join('\n');

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: UiPressable(
          onTap: widget.onTap,
          hoverColor: Colors.transparent,
          child: Semantics(
            label: copy.homeOpenDocumentSemanticsLabel(title),
            button: true,
            explicitChildNodes: true,
            child: ExcludeSemantics(
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: AspectRatio(
                        aspectRatio: 1.18,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _paper(
                              context,
                              background: Color.lerp(
                                tokens.text,
                                tokens.panelElevated,
                                .55,
                              )!,
                              width: .8,
                              height: .92,
                              turns: lifted
                                  ? .02
                                  : seed.isEven
                                  ? .028
                                  : -.024,
                              dy: lifted ? -3 : 0,
                              child: _ruledLines(tokens, seed, alpha: .16),
                            ),
                            _paper(
                              context,
                              background: Color.lerp(
                                tokens.info,
                                tokens.panelElevated,
                                .78,
                              )!,
                              width: .9,
                              height: .8,
                              turns: lifted
                                  ? 0
                                  : seed.isEven
                                  ? -.018
                                  : .016,
                              dy: lifted ? -1.5 : 0,
                              child: _ruledLines(tokens, seed + 1, alpha: .22),
                            ),
                            _paper(
                              context,
                              background: tokens.panelElevated,
                              width: .84,
                              height: .97,
                              turns: lifted
                                  ? 0
                                  : seed.isEven
                                  ? -.008
                                  : .007,
                              dy: lifted ? -5 : 0,
                              child: _noteFace(context, bodyText),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: AppControlSize.regular,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppControlSize.compact,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.notebookPen,
                            size: AppIconSize.small,
                            color: tokens.info,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Tooltip(
                              message: details,
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodySmall(
                                  context,
                                  color: tokens.text,
                                ),
                              ),
                            ),
                          ),
                          if (isDaily) ...[
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              'Daily · ${note.dailyNoteDate}',
                              maxLines: 1,
                              style: AppTypography.bodySmall(
                                context,
                                color: tokens.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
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

  Widget _noteFace(BuildContext context, String excerpt) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.notebookPen, size: 14, color: tokens.info),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  widget.note.title.trim().isEmpty
                      ? CreativeStudioLocalizations.of(
                          context,
                        ).homeUntitledNoteLabel
                      : widget.note.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Playfair Display',
                    fontStyle: FontStyle.italic,
                    fontSize: 15,
                    color: tokens.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: Text(
              excerpt,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: tokens.text.withValues(alpha: .78),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _formatDate(widget.note.updatedAt),
            style: TextStyle(
              fontSize: 11,
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ruledLines(AppTokens tokens, int seed, {required double alpha}) {
    Widget line(double widthFactor) => FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: 5,
        decoration: BoxDecoration(
          color: tokens.text.withValues(alpha: alpha),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(.55),
          const SizedBox(height: 10),
          line(.85),
          const SizedBox(height: 9),
          line(.7),
          const SizedBox(height: 9),
          line(seed.isEven ? .92 : .6),
        ],
      ),
    );
  }

  Widget _paper(
    BuildContext context, {
    required Color background,
    required double width,
    required double height,
    required double turns,
    required double dy,
    required Widget child,
  }) {
    final tokens = context.appTokens;
    return FractionallySizedBox(
      widthFactor: width,
      heightFactor: height,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: dy == 0 ? 0 : dy, end: dy),
        duration: AppMotion.durationFor(context, AppMotion.hover),
        curve: AppMotion.smoothCurve,
        builder: (context, offset, child) =>
            Transform.translate(offset: Offset(0, offset), child: child),
        child: AnimatedRotation(
          turns: turns,
          duration: AppMotion.durationFor(context, AppMotion.hover),
          curve: AppMotion.smoothCurve,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppSpacing.xs),
              boxShadow: [
                BoxShadow(
                  color: tokens.raisedShadow.withValues(alpha: .18),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  static String _excerptOf(String markdown) {
    final plain = markdown
        .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\[([^\]]*)\]\([^)]*\)'), r'$1')
        .replaceAll(RegExp(r'[#>*`~\-+]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.length <= 220) return plain;
    return '${plain.substring(0, 220).trimRight()}…';
  }

  static String _formatDate(DateTime value) {
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

/// Shared excerpt helper reused by [TrashDeckCard] data lines. Kept tiny and
/// pure so both deck cards derive text the same way.
String noteExcerptOf(String markdown) =>
    _NoteDeckCardState._excerptOf(markdown);

/// Localized "open note" semantics without hardcoding copy at call sites.
String noteOpenSemanticsLabel(BuildContext context, String title) {
  final copy = CreativeStudioLocalizations.of(context);
  return copy.homeOpenDocumentSemanticsLabel(
    title.trim().isEmpty ? copy.homeUntitledNoteLabel : title,
  );
}
