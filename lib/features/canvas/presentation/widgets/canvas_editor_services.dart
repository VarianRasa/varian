/// Root-only capabilities that can be composed around the shared canvas editor.
///
/// The editor surface owns document editing. Hosts choose which project-level
/// services should be active without asking the editor to infer its role from a
/// boolean mode flag.
class CanvasEditorServices {
  final bool showProjectHeader;
  final bool showLayersByDefault;
  final bool enableAutosave;
  final bool enableCollaboration;
  final bool enableAiStudio;
  final bool trackVideoObjectUrls;

  const CanvasEditorServices({
    required this.showProjectHeader,
    required this.showLayersByDefault,
    required this.enableAutosave,
    required this.enableCollaboration,
    required this.enableAiStudio,
    required this.trackVideoObjectUrls,
  });

  static const root = CanvasEditorServices(
    showProjectHeader: true,
    showLayersByDefault: false,
    enableAutosave: true,
    enableCollaboration: true,
    enableAiStudio: true,
    trackVideoObjectUrls: true,
  );

  static const embedded = CanvasEditorServices(
    showProjectHeader: false,
    showLayersByDefault: true,
    enableAutosave: false,
    enableCollaboration: false,
    enableAiStudio: false,
    trackVideoObjectUrls: false,
  );
}
