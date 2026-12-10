import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'web_host.dart';

/// Navigates from the landing page into the workspace canvas.
///
/// On the apex host this is an in-app route change to `/`. On the plus
/// subdomain it opens the apex host (the parent domain of the current
/// subdomain) in a new tab so the landing stays put.
Future<void> openWorkspaceCanvas(BuildContext context) async {
  await openCanvasEntryTarget(
    canvasEntryTarget,
    openUrl: (uri) async {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    },
    goInApp: (path) {
      if (context.mounted) context.go(path);
    },
  );
}
