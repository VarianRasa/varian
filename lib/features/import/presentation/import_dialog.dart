import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/import/import_service.dart';

class ImportDialog extends ConsumerStatefulWidget {
  const ImportDialog({super.key});

  @override
  ConsumerState<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends ConsumerState<ImportDialog> {
  int _tabIndex = 0;

  final _mermaidController = TextEditingController(
    text: '''graph TD
A[Start Process] --> B{Verify Credentials}
B -->|Valid| C(Open Dashboard)
B -->|Invalid| D[Show Error]''',
  );
  final _drawioController = TextEditingController(
    text: '''<mxGraphModel>
  <root>
    <mxCell id="0"/>
    <mxCell id="1" parent="0"/>
    <mxCell id="2" value="Start Node" style="ellipse;whiteSpace=wrap;html=1;" vertex="1" parent="1">
      <mxGeometry x="120" y="80" width="120" height="60" as="geometry"/>
    </mxCell>
    <mxCell id="3" value="Decision" style="rhombus;whiteSpace=wrap;html=1;" vertex="1" parent="1">
      <mxGeometry x="320" y="70" width="140" height="80" as="geometry"/>
    </mxCell>
    <mxCell id="4" value="Approved" edge="1" parent="1" source="2" target="3">
      <mxGeometry relative="1" as="geometry"/>
    </mxCell>
  </root>
</mxGraphModel>''',
  );
  final _pumlController = TextEditingController(
    text: '''@startuml
start -> verify : Submit Form
verify -> success : Valid
@enduml''',
  );
  final _jsonController = TextEditingController();

  @override
  void dispose() {
    _mermaidController.dispose();
    _drawioController.dispose();
    _pumlController.dispose();
    _jsonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 32).clamp(280.0, 620.0);
    final height = (size.height - 32).clamp(360.0, 520.0);

    return FDialog(
      semanticsLabel: 'Import diagram or document',
      constraints: BoxConstraints(minWidth: 280, maxWidth: width),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.input_outlined, color: tokens.accent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'IMPORT DIAGRAM / DOCUMENT',
                      style: style.titleTextStyle,
                    ),
                  ),
                  UiIconButton(
                    icon: Icons.close,
                    tooltip: 'Close import dialog',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FTabs(
                control: FTabControl.lifted(
                  index: _tabIndex,
                  onChange: (index) => setState(() => _tabIndex = index),
                ),
                scrollable: true,
                expands: true,
                children: [
                  FTabEntry(
                    label: const Text('MERMAID'),
                    child: _buildCodeEditor(
                      _mermaidController,
                      'Paste Mermaid flowchart syntax here...',
                    ),
                  ),
                  FTabEntry(
                    label: const Text('DRAW.IO XML'),
                    child: _buildCodeEditor(
                      _drawioController,
                      'Paste Draw.io / mxGraphModel XML syntax here...',
                    ),
                  ),
                  FTabEntry(
                    label: const Text('PLANTUML'),
                    child: _buildCodeEditor(
                      _pumlController,
                      'Paste PlantUML diagram syntax here...',
                    ),
                  ),
                  FTabEntry(
                    label: const Text('CANVAS JSON'),
                    child: _buildCodeEditor(
                      _jsonController,
                      'Paste raw CanvasDocument JSON structure here...',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(context),
                    variant: FButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: _handleImport,
                    prefix: const Icon(Icons.input_outlined),
                    child: const Text('Import Nodes'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCodeEditor(TextEditingController controller, String hint) {
    return UiTextField(
      controller: controller,
      hint: hint,
      expands: true,
      minLines: null,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
    );
  }

  void _handleImport() {
    late final ImportResult result;
    switch (_tabIndex) {
      case 0:
        result = ImportService.importFromMermaid(
          _mermaidController.text.trim(),
        );
        break;
      case 1:
        result = ImportService.importFromDrawioXml(
          _drawioController.text.trim(),
        );
        break;
      case 2:
        result = ImportService.importFromPlantUml(_pumlController.text.trim());
        break;
      case 3:
        result = ImportService.importFromJson(_jsonController.text.trim());
        break;
    }

    if (!result.isSuccess || result.nodes.isEmpty) {
      showUiToast(
        context,
        result.error ?? 'No valid nodes discovered to import.',
        variant: UiToastVariant.error,
      );
      return;
    }

    for (final node in result.nodes) {
      ref.read(documentNodesProvider.notifier).addNode(node);
    }
    for (final edge in result.edges) {
      ref.read(documentEdgesProvider.notifier).addEdge(edge);
    }

    Navigator.pop(context);
    showUiToast(
      context,
      'Imported ${result.nodes.length} nodes & ${result.edges.length} edges successfully.',
      variant: UiToastVariant.success,
    );
  }
}
