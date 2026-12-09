import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

MaterialApp _app({required Widget child}) => MaterialApp(
  theme: AppTheme.darkTheme,
  localizationsDelegates: const [
    shadcn.ShadcnLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en', 'US')],
  home: AppThemeScope(data: AppTheme.darkTheme, child: child),
);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  List<CanvasNode> nodes = const [],
  List<CanvasEdge> edges = const [],
  required String selectedId,
}) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(documentNodesProvider.notifier).setNodes(nodes);
  if (edges.isNotEmpty) {
    container.read(documentEdgesProvider.notifier).setEdges(edges);
  }
  container.read(selectionProvider.notifier).select(selectedId);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _app(
        child: const Align(
          alignment: Alignment.topLeft,
          child: InspectorPanel(width: 420),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Finder _labeledField(String label) => find.byWidgetPredicate(
  (widget) => widget is UiTextField && widget.label == label,
);

Future<void> _enterLabeled(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = _labeledField(label);
  await _scrollTo(tester, field);
  await tester.enterText(field, value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('file attachment details labels and styling toggles', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'file1',
      type: NodeType.fileCard,
      x: 0,
      y: 0,
      width: 320,
      height: 200,
      payload: FilePayload(
        fileName: 'Spec.pdf',
        fileExtension: 'PDF',
        fileSizeText: '2.4 MB',
        description: 'Draft',
        hasShadow: true,
      ),
    );
    final container = await _pump(tester, nodes: [node], selectedId: 'file1');
    await _scrollTo(tester, find.text('FILE ATTACHMENT'));
    expect(
      find.byKey(const ValueKey('inspector-file-details')),
      findsOneWidget,
    );
    expect(find.text('Spec.pdf'), findsWidgets);
    expect(find.text('2.4 MB • PDF'), findsOneWidget);
    expect(find.text('Open / Preview'), findsOneWidget);

    await _enterLabeled(tester, 'File Name / Title', 'Final.pdf');
    var payload =
        container
                .read(documentNodesProvider)
                .firstWhere((n) => n.id == 'file1')
                .payload
            as FilePayload;
    expect(payload.fileName, 'Final.pdf');

    await _enterLabeled(tester, 'Description / Note (Optional)', 'Signed');
    payload =
        container
                .read(documentNodesProvider)
                .firstWhere((n) => n.id == 'file1')
                .payload
            as FilePayload;
    expect(payload.description, 'Signed');

    await _scrollTo(tester, find.text('CARD STYLING'));
    expect(find.text('Badge Color'), findsOneWidget);
    expect(find.text('Card Background'), findsOneWidget);
    expect(find.text('Border Color'), findsOneWidget);
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('inspector-shadow-toggle')),
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('inspector-shadow-toggle')),
        matching: find.bySemanticsLabel('Drop Shadow'),
      ),
    );
    await tester.pumpAndSettle();
    payload =
        container
                .read(documentNodesProvider)
                .firstWhere((n) => n.id == 'file1')
                .payload
            as FilePayload;
    expect(payload.hasShadow, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('connector header routing anchors markers label', (tester) async {
    final edge = CanvasEdge(
      id: 'edge1',
      sourceNodeId: 'a',
      targetNodeId: 'b',
      routing: ConnectorRouting.orthogonal,
      label: 'Yes',
    );
    final container = await _pump(tester, edges: [edge], selectedId: 'edge1');
    await _scrollTo(tester, find.text('SMART CONNECTOR'));
    expect(find.text('ROUTING & ANCHORS'), findsOneWidget);
    expect(find.text('Source Anchor'), findsOneWidget);
    expect(find.text('Target Anchor'), findsOneWidget);
    expect(find.text('ENDPOINTS & CAPS'), findsOneWidget);
    expect(find.text('Start Marker'), findsOneWidget);
    expect(find.text('End Marker'), findsOneWidget);

    await _enterLabeled(tester, 'Stroke Width', '5');
    var updated = container
        .read(documentEdgesProvider)
        .firstWhere((e) => e.id == 'edge1');
    expect(updated.strokeWidth, 5);

    final labelField = find.byKey(const ValueKey('edge_label_edge1'));
    await _scrollTo(tester, labelField);
    await tester.enterText(labelField, 'No');
    await tester.pumpAndSettle();
    updated = container
        .read(documentEdgesProvider)
        .firstWhere((e) => e.id == 'edge1');
    expect(updated.label, 'No');
    expect(tester.takeException(), isNull);
  });

  testWidgets('connector delete clears edge and selection', (tester) async {
    final edge = CanvasEdge(id: 'edge2', sourceNodeId: 'a', targetNodeId: 'b');
    final container = await _pump(tester, edges: [edge], selectedId: 'edge2');
    await _scrollTo(tester, find.byTooltip('Delete connector'));
    await tester.tap(find.byTooltip('Delete connector'));
    await tester.pumpAndSettle();
    expect(container.read(documentEdgesProvider), isEmpty);
    expect(container.read(selectionProvider), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
