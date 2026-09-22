import 'package:flutter/material.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/features/search/search_service.dart';

class SearchDialog extends ConsumerStatefulWidget {
  final void Function(String nodeId)? onSelectNode;

  const SearchDialog({super.key, this.onSelectNode});

  @override
  ConsumerState<SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends ConsumerState<SearchDialog> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(homeProjectsProvider).isLoading) return;
      unawaited(ref.read(homeProjectsProvider.notifier).loadProjects());
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(documentNodesProvider);
    final projects = ref.watch(homeProjectsProvider).value ?? [];
    final nodeResults = SearchService.searchNodes(nodes, _query);
    final projectResults = projects.where((p) {
      return p.name.toLowerCase().contains(_query.trim().toLowerCase());
    }).toList();
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 32).clamp(280.0, 420.0);
    final height = (size.height - 32).clamp(280.0, 360.0);

    return FDialog(
      semanticsLabel: 'Search canvas objects and projects',
      constraints: BoxConstraints(minWidth: 280, maxWidth: width),
      builder: (context, style) => SizedBox(
        width: width,
        height: height + 108,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: UiTextField(
                      controller: _controller,
                      hint: 'Search canvas objects & projects...',
                      autofocus: true,
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(width: 8),
                  UiIconButton(
                    icon: Icons.close,
                    tooltip: 'Close search',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _query.trim().isEmpty
                    ? const UiEmptyState(
                        icon: Icons.search,
                        title: 'TYPE TO SEARCH',
                        message: 'Find canvas objects and project documents.',
                      )
                    : (nodeResults.isEmpty && projectResults.isEmpty)
                    ? const UiEmptyState(
                        icon: Icons.search_off,
                        title: 'NO RESULTS',
                        message: 'Try another search term.',
                      )
                    : ListView(
                        children: [
                          if (projectResults.isNotEmpty) ...[
                            _sectionHeader('PROJECTS'),
                            ...projectResults.map(_projectTile),
                          ],
                          if (nodeResults.isNotEmpty) ...[
                            _sectionHeader('CANVAS OBJECTS'),
                            ...nodeResults.map(_nodeTile),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  onPressed: () => Navigator.pop(context),
                  variant: FButtonVariant.ghost,
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
    child: UiSectionHeader(title: label),
  );

  Widget _projectTile(dynamic project) {
    final tokens = context.theme.appTokens;
    return UiButton(
      onPressed: () => Navigator.pop(context),
      variant: FButtonVariant.ghost,
      prefix: Icon(Icons.folder_outlined, size: 18, color: tokens.accent),
      child: Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              project.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.text, fontSize: 13),
            ),
            Text(
              'Project',
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _nodeTile(SearchResult result) {
    final tokens = context.theme.appTokens;
    return UiButton(
      onPressed: () {
        final nodeId = result.nodeId;
        if (nodeId == null) return;
        widget.onSelectNode?.call(nodeId);
        Navigator.pop(context);
      },
      variant: FButtonVariant.ghost,
      prefix: Icon(result.icon, size: 18, color: result.color),
      child: Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.text, fontSize: 13),
            ),
            Text(
              result.subtitle,
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
