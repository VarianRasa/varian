import 'dart:async';

import 'package:varian/features/canvas/domain/project_scan.dart';

/// Web stub (phase 4B): browsers cannot walk a local filesystem, so the
/// source yields nothing and the scanner's platform gate reports
/// `unsupportedPlatform` as data. Kept behind the conditional export in
/// `project_scan_source.dart`, mirroring `ai_agent_runtime_stub.dart`.
class UnsupportedProjectScanSource implements ProjectScanSource {
  const UnsupportedProjectScanSource();

  @override
  Stream<ProjectScanEntryOrFailure> listEntries(String rootPath) =>
      const Stream<ProjectScanEntryOrFailure>.empty();
}

/// Creates the platform-appropriate scan source (stub on web).
ProjectScanSource createProjectScanSource() =>
    const UnsupportedProjectScanSource();
