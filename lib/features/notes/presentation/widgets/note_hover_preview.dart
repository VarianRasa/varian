import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';

/// Builds a clean plain-text excerpt from [markdown] for hover preview cards.
String buildNoteHoverPreviewExcerpt(String markdown, {int maxChars = 220}) {
  final body = stripWorkspaceNoteIdMarkers(
    parseNoteMarkdownMetadata(markdown).body,
  );
  if (body.trim().isEmpty) return '';

  var plain = body
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' [code] ')
      .replaceAll(RegExp(r'~~~[\s\S]*?~~~'), ' [code] ')
      .replaceAll(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), r'$1')
      .replaceAllMapped(RegExp(r'\[\[([^\]\n|]+)(?:\|([^\]\n]*))?\]\]'), (m) {
        final alias = m.group(2)?.trim();
        if (alias != null && alias.isNotEmpty) return alias;
        return m.group(1)?.trim() ?? '';
      })
      .replaceAll(RegExp(r'\[([^\]]+)\]\([^)]*\)'), r'$1')
      .replaceAll(RegExp(r'^\s{0,3}#{1,6}\s+', multiLine: true), '')
      .replaceAll(
        RegExp(r'^\s{0,3}(?:[-+*]|\d+[.)])\s+\[[ xX]\]\s*', multiLine: true),
        '• ',
      )
      .replaceAll(RegExp(r'^\s{0,3}>\s?', multiLine: true), '')
      .replaceAll(RegExp(r'[*_`~]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  if (plain.length <= maxChars) return plain;
  return '${plain.substring(0, math.max(1, maxChars - 1)).trimRight()}…';
}

/// Shows a debounced hover preview card for [note] without stealing pointer
/// events or leaving active timers after disposal.
class NoteHoverPreviewTrigger extends StatefulWidget {
  const NoteHoverPreviewTrigger({
    required this.note,
    required this.child,
    this.delay = const Duration(milliseconds: 250),
    this.enabled = true,
    super.key,
  });

  final WorkspaceNote? note;
  final Widget child;
  final Duration delay;
  final bool enabled;

  @override
  State<NoteHoverPreviewTrigger> createState() =>
      _NoteHoverPreviewTriggerState();
}

class _NoteHoverPreviewTriggerState extends State<NoteHoverPreviewTrigger> {
  Timer? _hoverTimer;
  OverlayEntry? _overlayEntry;
  Offset? _lastPointerGlobal;

  @override
  void didUpdateWidget(covariant NoteHoverPreviewTrigger oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || widget.note?.id != oldWidget.note?.id) {
      _cancelAndHide();
    }
  }

  @override
  void deactivate() {
    _cancelAndHide();
    super.deactivate();
  }

  @override
  void dispose() {
    _cancelAndHide();
    super.dispose();
  }

  void _scheduleShow() {
    if (!widget.enabled || widget.note == null) return;
    _hoverTimer?.cancel();
    _hoverTimer = Timer(widget.delay, _showOverlay);
  }

  void _cancelAndHide() {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    _removeOverlay();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry?.dispose();
    _overlayEntry = null;
  }

  void _showOverlay() {
    _hoverTimer = null;
    if (!mounted || !widget.enabled) return;
    final note = widget.note;
    if (note == null) return;
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    _removeOverlay();

    final screenSize = MediaQuery.sizeOf(context);
    final anchorTopLeft = renderBox.localToGlobal(Offset.zero);
    final anchorSize = renderBox.size;
    const cardWidth = 280.0;
    const estimatedCardHeight = 148.0;
    const gap = 8.0;

    final preferredLeft = _lastPointerGlobal != null
        ? _lastPointerGlobal!.dx + 12
        : anchorTopLeft.dx;
    final left = preferredLeft
        .clamp(
          AppSpacing.sm,
          math.max(AppSpacing.sm, screenSize.width - cardWidth - AppSpacing.sm),
        )
        .toDouble();

    final belowTop = anchorTopLeft.dy + anchorSize.height + gap;
    final fitsBelow =
        belowTop + estimatedCardHeight <= screenSize.height - AppSpacing.sm;
    final top = fitsBelow
        ? belowTop
        : math.max(AppSpacing.sm, anchorTopLeft.dy - estimatedCardHeight - gap);

    final excerpt = buildNoteHoverPreviewExcerpt(note.markdownContent);
    final displayTitle = note.title.trim().isEmpty
        ? 'Untitled Note'
        : note.title.trim();

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final tokens = overlayContext.appTokens;
        return Positioned(
          left: left,
          top: top,
          width: cardWidth,
          child: IgnorePointer(
            ignoring: true,
            child: Material(
              color: Colors.transparent,
              child: Container(
                key: ValueKey('note-hover-preview-${note.id}'),
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.raisedShadow,
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          shadcn.LucideIcons.fileText,
                          size: 13,
                          color: tokens.accent,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(overlayContext).textTheme.bodySmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      excerpt.isEmpty
                          ? (note.hasMarkdownContent
                                ? 'Empty note'
                                : 'Open note to view content')
                          : excerpt,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(overlayContext).textTheme.labelSmall
                          ?.copyWith(color: tokens.textMuted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_overlayEntry!);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || widget.note == null) {
      return widget.child;
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _cancelAndHide(),
      child: MouseRegion(
        opaque: false,
        onEnter: (event) {
          _lastPointerGlobal = event.position;
          _scheduleShow();
        },
        onExit: (_) => _cancelAndHide(),
        child: widget.child,
      ),
    );
  }
}
