import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/workspace_note_project_scope.dart';
import 'package:varian/features/notes/domain/workspace_note_template.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class NotesTemplatesScreen extends ConsumerStatefulWidget {
  const NotesTemplatesScreen({this.projectId, super.key});

  final String? projectId;

  @override
  ConsumerState<NotesTemplatesScreen> createState() =>
      _NotesTemplatesScreenState();
}

class _NotesTemplatesScreenState extends ConsumerState<NotesTemplatesScreen> {
  static const _privateScopeValue = '__private__';
  String? _projectId;
  String? _accountId;
  List<WorkspaceNoteTemplate> _templates = const [];
  List<WorkspaceNoteProjectScope> _editableScopes = const [];
  bool _loading = true;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _projectId = widget.projectId;
    _accountId = ref.read(workspaceNotesProvider).accountId;
    _load();
    _loadProjectScopes();
  }

  Future<void> _loadProjectScopes() async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) return;
    try {
      final scopes = await ref
          .read(workspaceNoteRepositoryProvider)
          .listEditableNoteProjectScopes(expectedAccountId: accountId);
      if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
        return;
      }
      setState(() => _editableScopes = scopes);
    } catch (_) {
      // Optional scope discovery; local/fake repositories may return empty or throw.
    }
  }

  Future<void> _load() async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) return;
    final projectId = _projectId;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _accountId = accountId;
    });
    try {
      final templates = await ref
          .read(workspaceNoteRepositoryProvider)
          .listTemplates(projectId: projectId, expectedAccountId: accountId);
      if (!_isCurrent(generation, accountId, projectId)) return;
      setState(() {
        _templates = templates;
        _loading = false;
      });
    } catch (error) {
      if (!_isCurrent(generation, accountId, projectId)) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  bool _isCurrent(int generation, String accountId, String? projectId) =>
      mounted &&
      generation == _generation &&
      _projectId == projectId &&
      ref.read(workspaceNotesProvider).accountId == accountId;

  Future<void> _saveTemplate({WorkspaceNoteTemplate? template}) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null || accountId != _accountId) return;
    final projectId = _projectId;
    final result = await showUiDialog<({String title, String markdown})>(
      context: context,
      builder: (_) => _TemplateFormDialog(template: template),
    );
    if (result == null || !_isCurrent(_generation, accountId, projectId)) {
      return;
    }
    try {
      final repository = ref.read(workspaceNoteRepositoryProvider);
      final saved = template == null
          ? await repository.createTemplate(
              title: result.title,
              markdownContent: result.markdown,
              projectId: projectId,
              expectedAccountId: accountId,
            )
          : await repository.updateTemplate(
              template,
              title: result.title,
              markdownContent: result.markdown,
              expectedAccountId: accountId,
            );
      if (!_isCurrent(_generation, accountId, projectId)) return;
      setState(() {
        _templates = [
          saved,
          ..._templates.where((item) => item.id != saved.id),
        ];
      });
    } catch (error) {
      if (!_isCurrent(_generation, accountId, projectId)) return;
      _showError();
    }
  }

  Future<void> _deleteTemplate(WorkspaceNoteTemplate template) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null || accountId != _accountId) return;
    final projectId = _projectId;
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (context) => UiDialog(
        semanticsLabel: 'Delete template?',
        constraints: AppResponsive.dialogConstraints(context, maxWidth: 420),
        builder: (context, _) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: 'Delete template?',
                subtitle:
                    '“${template.title}” will be removed from this scope.',
                icon: shadcn.LucideIcons.trash2,
                onClose: () => Navigator.pop(context, false),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  UiButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !_isCurrent(_generation, accountId, projectId)) {
      return;
    }
    try {
      await ref
          .read(workspaceNoteRepositoryProvider)
          .deleteTemplate(template: template, expectedAccountId: accountId);
      if (!_isCurrent(_generation, accountId, projectId)) return;
      setState(() {
        _templates = _templates
            .where((item) => item.id != template.id)
            .toList(growable: false);
      });
    } catch (error) {
      if (!_isCurrent(_generation, accountId, projectId)) return;
      _showError();
    }
  }

  void _showError() {
    showUiToast(
      context,
      'Template action failed. Check access and retry.',
      variant: UiToastVariant.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final notesState = ref.watch(workspaceNotesProvider);
    final accountId = notesState.accountId;
    if (accountId != _accountId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _generation++;
        _templates = const [];
        _editableScopes = const [];
        _loading = true;
        _error = null;
        _accountId = accountId;
        if (accountId != null) {
          _load();
          _loadProjectScopes();
        }
        setState(() {});
      });
    }
    final projectLabels = <String, String>{};
    for (final scope in _editableScopes) {
      projectLabels[scope.id] = scope.name;
    }
    final homeProjects =
        ref.watch(homeProjectsProvider).valueOrNull ??
        const <LocalProjectMetadata>[];
    for (final project in homeProjects) {
      if (project.name.trim().isNotEmpty) {
        projectLabels.putIfAbsent(project.id, () => project.name.trim());
      }
    }
    for (final note in notesState.notes) {
      final pid = note.projectId;
      if (pid != null && pid.isNotEmpty) {
        projectLabels.putIfAbsent(pid, () => pid);
      }
    }
    if (widget.projectId != null && widget.projectId!.isNotEmpty) {
      projectLabels.putIfAbsent(widget.projectId!, () => widget.projectId!);
    }
    if (_projectId != null && _projectId!.isNotEmpty) {
      projectLabels.putIfAbsent(_projectId!, () => _projectId!);
    }
    final sortedProjectIds = projectLabels.keys.toList()..sort();
    final scopeItems = <String, String>{
      'Private': _privateScopeValue,
      for (final id in sortedProjectIds)
        'Shared project (${projectLabels[id]})': id,
    };
    return UiPageScaffold(
      title: const Text('Notes templates'),
      leading: UiIconButton(
        tooltip: 'Back to Notes',
        onPressed: () => context.go('/notes'),
        icon: shadcn.LucideIcons.chevronLeft,
      ),
      actions: [
        UiButton(
          key: const ValueKey('notes-templates-canvas-action'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          onPressed: () => context.go('/'),
          child: const Text('Canvas'),
        ),
        UiIconButton(
          tooltip: 'Create template',
          onPressed: _loading || accountId == null
              ? null
              : () => _saveTemplate(),
          icon: shadcn.LucideIcons.plus,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.md,
            ),
            child: UiSelect<String>(
              key: ValueKey('template-scope-${widget.projectId}'),
              label: 'Template scope',
              value: _projectId == null ? _privateScopeValue : _projectId!,
              items: scopeItems,
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _projectId = value == _privateScopeValue ? null : value;
                });
                _load();
              },
            ),
          ),
          const AppDivider(),
          Expanded(
            child: accountId == null
                ? const UiEmptyState(
                    icon: shadcn.LucideIcons.lock,
                    title: 'Sign in to manage templates.',
                    message: 'Templates sync to your workspace account.',
                  )
                : _buildTemplateList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateList() {
    if (_loading) return const Center(child: UiLoadingState());
    if (_error != null) {
      return UiEmptyState(
        icon: shadcn.LucideIcons.circleAlert,
        title: 'Templates could not be loaded.',
        message: 'Check your connection and retry.',
        action: UiButton(
          variant: UiButtonVariant.outline,
          onPressed: _load,
          child: const Text('Retry'),
        ),
      );
    }
    if (_templates.isEmpty) {
      return const UiEmptyState(
        icon: shadcn.LucideIcons.fileText,
        title: 'No templates in this scope. Create one to get started.',
        message: 'Reuse structured Markdown templates across your notes.',
      );
    }
    return AppScrollFade(
      child: AppHoverListScope(
        child: ListView.separated(
          padding: AppResponsive.pagePadding(context),
          itemCount: _templates.length,
          separatorBuilder: (_, _) => const AppDivider(),
          itemBuilder: (context, index) {
            final template = _templates[index];
            final tokens = context.appTokens;
            return AppHoverListItem(
              itemId: template.id,
              child: AppInteractiveRow(
                key: ValueKey('note-template-${template.id}'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            template.title,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            _templatePreviewSnippet(template.markdownContent),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                        ],
                      ),
                    ),
                    UiIconButton(
                      tooltip: 'Edit ${template.title}',
                      onPressed: () => _saveTemplate(template: template),
                      icon: shadcn.LucideIcons.pencil,
                      size: UiButtonSize.sm,
                    ),
                    UiIconButton(
                      tooltip: 'Delete ${template.title}',
                      onPressed: () => _deleteTemplate(template),
                      icon: shadcn.LucideIcons.trash2,
                      size: UiButtonSize.sm,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TemplateFormDialog extends StatefulWidget {
  const _TemplateFormDialog({this.template});

  final WorkspaceNoteTemplate? template;

  @override
  State<_TemplateFormDialog> createState() => _TemplateFormDialogState();
}

class _TemplateFormDialogState extends State<_TemplateFormDialog> {
  late final TextEditingController _title;
  String? _titleError;
  late final TextEditingController _markdown;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.template?.title ?? '');
    _markdown = TextEditingController(
      text: widget.template?.markdownContent ?? '',
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _markdown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final heading = widget.template == null
        ? 'Create template'
        : 'Edit template';
    return UiDialog(
      semanticsLabel: heading,
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      builder: (context, _) => SingleChildScrollView(
        padding: AppResponsive.dialogPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: heading,
              subtitle: 'Tokens: {{date}}, {{title}}, {{aliases}}',
              icon: shadcn.LucideIcons.copy,
              onClose: () => Navigator.pop(context),
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              controller: _title,
              autofocus: true,
              onChanged: (_) => setState(() => _titleError = null),
              label: 'Title',
              description: _titleError,
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              controller: _markdown,
              minLines: 6,
              maxLines: 12,
              label: 'Markdown',
              description: 'Tokens: {{date}}, {{title}}, {{aliases}}',
            ),
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  onPressed: () {
                    if (_title.text.trim().isEmpty) {
                      setState(() => _titleError = 'Enter a template title.');
                      return;
                    }
                    Navigator.pop(context, (
                      title: _title.text,
                      markdown: _markdown.text,
                    ));
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _templatePreviewSnippet(String markdown) {
  final lines = markdown
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty && line != '---')
      .take(2)
      .toList(growable: false);
  return lines.isEmpty ? 'Empty template' : lines.join(' · ');
}
