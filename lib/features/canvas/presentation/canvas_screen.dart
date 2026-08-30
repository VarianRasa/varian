import 'package:flutter/material.dart';

import '../../../app/widgets/desktop_window_title_bar.dart';
import '../state/open_document_tabs_provider.dart';
import 'widgets/canvas_editor_services.dart';
import 'widgets/canvas_editor_surface.dart';

/// Compatibility facade for the project-level canvas route.
///
/// The shared editor lives in [CanvasEditorSurface]. This facade supplies the
/// root project services while preserving the existing public route API.
class CanvasScreen extends StatelessWidget {
  final String projectId;
  final String projectName;
  final bool readOnly;
  final Future<void> Function(String newName)? onProjectNameChanged;
  final Future<void> Function(BuildContext context)? onCreateProject;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectDocument;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseDocument;

  const CanvasScreen({
    super.key,
    required this.projectId,
    this.projectName = 'Untitled Project',
    this.readOnly = false,
    this.onProjectNameChanged,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
  });

  @override
  Widget build(BuildContext context) => DesktopWindowTitleBar(
    activeProjectId: projectId,
    onCreateProject: onCreateProject,
    onSelectDocument: onSelectDocument,
    onCloseDocument: onCloseDocument,
    child: CanvasEditorSurface(
      projectId: projectId,
      projectName: projectName,
      readOnly: readOnly,
      services: CanvasEditorServices.root,
      onProjectNameChanged: onProjectNameChanged,
      onCreateProject: onCreateProject,
      onSelectDocument: onSelectDocument,
      onCloseDocument: onCloseDocument,
    ),
  );
}
