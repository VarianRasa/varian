import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../localization/app_localizations.dart';
import '../theme.dart';
import 'ui_primitives.dart';

Widget buildRouteErrorScreen(BuildContext context, GoRouterState state) =>
    const RouteErrorScreen();

class RouteErrorScreen extends StatelessWidget {
  const RouteErrorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: copy.routeErrorTitle,
      child: UiPageScaffold(
        title: const SizedBox.shrink(),
        childPad: true,
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: AppStaggeredEntrance(
                child: UiSurface(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: context.appTokens.warning.withValues(
                            alpha: 0.12,
                          ),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          LucideIcons.link,
                          size: 22,
                          color: context.appTokens.warning,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ExcludeSemantics(
                        child: Text(
                          copy.routeErrorTitle,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        copy.routeErrorDescription,
                        textAlign: TextAlign.center,
                        style: AppTypography.body(
                          context,
                          color: context.appTokens.textMuted,
                        ),
                      ),
                      const AppDivider(
                        variant: AppDividerVariant.small,
                        alignment: Alignment.center,
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                      ),
                      UiButton(
                        onPressed: () => context.go('/'),
                        prefix: const Icon(LucideIcons.house),
                        child: Text(copy.routeErrorHomeAction),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
