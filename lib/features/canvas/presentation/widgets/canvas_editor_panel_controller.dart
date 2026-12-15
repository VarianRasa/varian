import 'package:flutter/foundation.dart';

enum StudioPanelTab { layers, workspace, ai }

/// Coordinates the single left studio and the independent inspector.
class CanvasEditorPanelController extends ChangeNotifier {
  CanvasEditorPanelController({
    bool initialShowLayers = false,
    bool initialShowInspector = true,
    bool initialShowWorkspace = false,
  }) : _leftTab = initialShowWorkspace
           ? StudioPanelTab.workspace
           : initialShowLayers
           ? StudioPanelTab.layers
           : null,
       _showInspector = initialShowInspector;

  StudioPanelTab? _leftTab;
  bool _showInspector;
  StudioPanelTab? get leftTab => _leftTab;
  bool get showLayers => _leftTab == StudioPanelTab.layers;
  bool get showInspector => _showInspector;
  bool get showWorkspace => _leftTab == StudioPanelTab.workspace;

  void toggleLayers() => setLayers(!showLayers);

  void toggleInspector() => setInspector(!_showInspector);

  void toggleWorkspace() => setWorkspace(!showWorkspace);

  void setWorkspace(bool value) {
    if (value || showWorkspace) {
      selectLeftTab(value ? StudioPanelTab.workspace : null);
    }
  }

  void setLayers(bool value) {
    if (value || showLayers) {
      selectLeftTab(value ? StudioPanelTab.layers : null);
    }
  }

  void selectLeftTab(StudioPanelTab? tab) {
    if (_leftTab == tab) return;
    _leftTab = tab;
    notifyListeners();
  }

  void setInspector(bool value) {
    if (_showInspector == value) return;
    _showInspector = value;
    notifyListeners();
  }
}
