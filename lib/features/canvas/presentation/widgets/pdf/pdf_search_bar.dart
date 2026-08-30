import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';

class PdfSearchBar extends StatefulWidget {
  final PdfTextSearcher textSearcher;
  final VoidCallback onClose;
  final bool isDarkTheme;

  const PdfSearchBar({
    super.key,
    required this.textSearcher,
    required this.onClose,
    required this.isDarkTheme,
  });

  @override
  State<PdfSearchBar> createState() => _PdfSearchBarState();
}

class _PdfSearchBarState extends State<PdfSearchBar> {
  final TextEditingController _textEditingController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _caseSensitive = false;

  @override
  void initState() {
    super.initState();
    widget.textSearcher.addListener(_onSearchUpdated);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    widget.textSearcher.removeListener(_onSearchUpdated);
    _textEditingController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onSearchUpdated() {
    if (mounted) {
      setState(() {});
    }
  }

  void _executeSearch(String query) {
    if (query.trim().isEmpty) {
      widget.textSearcher.resetTextSearch();
      return;
    }
    widget.textSearcher.startTextSearch(
      query,
      caseInsensitive: !_caseSensitive,
      searchImmediately: true,
    );
  }

  void _goToNext() {
    if (widget.textSearcher.hasMatches) {
      widget.textSearcher.goToNextMatch();
    }
  }

  void _goToPrev() {
    if (widget.textSearcher.hasMatches) {
      widget.textSearcher.goToPrevMatch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final searcher = widget.textSearcher;
    final totalMatches = searcher.matches.length;
    final currentIndex = searcher.currentIndex != null && totalMatches > 0
        ? searcher.currentIndex! + 1
        : 0;

    final tokens = widget.isDarkTheme ? AppTokens.dark : AppTokens.light;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.panelBorder),
        boxShadow: [
          BoxShadow(
            color: tokens.text.withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search, size: 18, color: tokens.textMuted),
          const SizedBox(width: 8),
          SizedBox(
            width: 200,
            child: UiTextField(
              controller: _textEditingController,
              hint: 'Search document...',
              onChanged: _executeSearch,
              onSubmitted: (_) => _goToNext(),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              searcher.isSearching
                  ? 'Searching...'
                  : totalMatches > 0
                  ? '$currentIndex / $totalMatches'
                  : _textEditingController.text.isNotEmpty
                  ? '0 found'
                  : '',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tokens.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 6),
          UiButton(
            onPressed: () {
              setState(() => _caseSensitive = !_caseSensitive);
              final query = _textEditingController.text;
              if (query.trim().isNotEmpty) {
                widget.textSearcher.resetTextSearch();
                Future.microtask(() {
                  if (!mounted) return;
                  widget.textSearcher.startTextSearch(
                    query,
                    caseInsensitive: !_caseSensitive,
                    searchImmediately: true,
                  );
                });
              }
            },
            variant: _caseSensitive
                ? FButtonVariant.primary
                : FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            child: const Text('Aa'),
          ),
          UiIconButton(
            icon: Icons.keyboard_arrow_up,
            tooltip: 'Previous Match (Shift+Enter)',
            onPressed: totalMatches > 0 ? _goToPrev : null,
          ),
          UiIconButton(
            icon: Icons.keyboard_arrow_down,
            tooltip: 'Next Match (Enter)',
            onPressed: totalMatches > 0 ? _goToNext : null,
          ),
          const SizedBox(width: 4),
          UiIconButton(
            icon: Icons.close,
            tooltip: 'Close Search (Esc)',
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }
}
