import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/domain/agent_cli_session.dart';

void main() {
  test('readiness context tracks collaboration edit requirements', () {
    const localCanvas = AgentCliReadyContext(
      userId: 'user',
      projectId: 'project',
      documentId: 'document',
    );
    const collaborationCanvas = AgentCliReadyContext(
      userId: 'user',
      projectId: 'project',
      documentId: 'document',
      requiresCollaborationEditPermission: true,
    );

    expect(localCanvas, isNot(collaborationCanvas));
  });
}
