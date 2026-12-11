import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';
import '../data/diagram_templates.dart';
import 'project_template.dart';

/// Onboarding scaffolder (study §7 task 9): "start from template"
/// runs the REAL template generator into a fresh project — never a
/// placeholder document.
///
/// The scaffold is a pure plan: [OnboardingScaffolder.plan] instantiates
/// the chosen template with FRESH ids (no collision with the user's
/// existing projects) and packages the result as a
/// [ScaffoldedProject] the caller persists through the normal store
/// path. Planning never throws: an empty/unknown template yields a
/// named refusal with zero nodes, so onboarding can show the reason
/// instead of crashing.
class OnboardingScaffolder {
  const OnboardingScaffolder._();

  /// Plans a new project from [template]. [existingNodeIds] /
  /// [existingEdgeIds] are the ids already used in the target store so
  /// instantiation remaps every copied id to a fresh one.
  static ScaffoldPlan plan(
    ProjectTemplate template, {
    Iterable<String> existingNodeIds = const <String>[],
    Iterable<String> existingEdgeIds = const <String>[],
  }) {
    final DiagramTemplateInstance instance;
    try {
      instance = template.instantiate(
        existingNodeIds: existingNodeIds,
        existingEdgeIds: existingEdgeIds,
      );
    } on ArgumentError catch (error) {
      return ScaffoldPlan.refused(
        'Template "${template.name}" is not available '
        '(${error.name ?? 'unknownTemplate'}).',
      );
    }
    if (instance.nodes.isEmpty) {
      return ScaffoldPlan.refused(
        'Template "${template.name}" produced no content; '
        'choose a template with nodes.',
      );
    }
    return ScaffoldPlan.ok(
      ScaffoldedProject(
        name: template.name,
        description: template.description,
        nodes: instance.nodes,
        edges: instance.edges,
        templateId: template.id,
      ),
    );
  }
}

/// The materialized new project: template content with fresh ids,
/// ready to persist.
class ScaffoldedProject {
  final String name;
  final String description;
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final String templateId;

  ScaffoldedProject({
    required this.name,
    required this.description,
    required this.nodes,
    required this.edges,
    required this.templateId,
  });
}

/// Result of planning: either a [ScaffoldedProject] or a named
/// refusal reason (data, never a throw).
class ScaffoldPlan {
  final ScaffoldedProject? project;
  final String? refusal;

  const ScaffoldPlan._(this.project, this.refusal);

  factory ScaffoldPlan.ok(ScaffoldedProject project) =>
      ScaffoldPlan._(project, null);

  const ScaffoldPlan.refused(String reason) : project = null, refusal = reason;

  bool get accepted => project != null;
}
