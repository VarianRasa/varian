import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/templates/domain/onboarding_scaffold.dart';
import 'package:varian/features/templates/domain/project_template.dart';

void main() {
  final now = DateTime.utc(2026, 12, 11);

  ProjectTemplate selectionTemplate() => ProjectTemplate(
    id: 'personal:starter',
    name: 'Starter board',
    description: 'A starter canvas.',
    scope: ProjectTemplateScope.personal,
    selectionNodes: [
      CanvasNode(
        id: 'parent',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 320,
        height: 180,
        payload: FramePayload(),
      ),
      CanvasNode(
        id: 'child',
        type: NodeType.rectangle,
        x: 10,
        y: 10,
        width: 100,
        height: 60,
        parentId: 'parent',
        payload: ShapePayload(),
      ),
    ],
    selectionEdges: const [
      CanvasEdge(id: 'edge', sourceNodeId: 'parent', targetNodeId: 'child'),
    ],
    createdAt: now,
    updatedAt: now,
  );

  test('start-from-template materializes fresh ids for every node/edge', () {
    final plan = OnboardingScaffolder.plan(
      selectionTemplate(),
      existingNodeIds: const ['parent', 'child'],
      existingEdgeIds: const ['edge'],
    );
    expect(plan.accepted, isTrue);
    final project = plan.project!;
    expect(project.name, 'Starter board');
    expect(project.nodes, hasLength(2));
    expect(project.edges, hasLength(1));

    final newIds = project.nodes.map((n) => n.id).toSet();
    expect(newIds.contains('parent'), isFalse);
    expect(newIds.contains('child'), isFalse);
    // Parent link remapped to the FRESH parent id.
    final child = project.nodes.firstWhere((n) => n.parentId != null);
    expect(newIds.contains(child.parentId), isTrue);
    expect(project.edges.single.id, isNot('edge'));
    expect(newIds.contains(project.edges.single.sourceNodeId), isTrue);
  });

  test('built-in diagram template scaffolds a real project plan', () {
    final catalog = ProjectTemplateCatalog.withBuiltIns();
    final builtIn = catalog.templates.firstWhere(
      (t) => t.diagramTemplateId != null,
    );
    final plan = OnboardingScaffolder.plan(builtIn);
    expect(plan.accepted, isTrue, reason: plan.refusal);
    expect(plan.project!.nodes, isNotEmpty);
    expect(plan.project!.templateId, builtIn.id);
  });

  test('empty template is a named refusal, never a throw', () {
    final empty = ProjectTemplate(
      id: 'personal:empty',
      name: 'Empty',
      description: 'Nothing here.',
      scope: ProjectTemplateScope.personal,
      createdAt: now,
      updatedAt: now,
    );
    final plan = OnboardingScaffolder.plan(empty);
    expect(plan.accepted, isFalse);
    expect(plan.refusal, contains('Empty'));
    expect(plan.project, isNull);
  });

  test('unknown built-in id is a named refusal, never a throw', () {
    final bogus = ProjectTemplate(
      id: 'builtin:nope',
      name: 'Bogus',
      description: 'Missing.',
      scope: ProjectTemplateScope.builtIn,
      diagramTemplateId: 'no-such-template',
      createdAt: now,
      updatedAt: now,
    );
    final plan = OnboardingScaffolder.plan(bogus);
    expect(plan.accepted, isFalse);
    expect(plan.refusal, contains('Bogus'));
  });
}
