import 'dart:async';

import '../../../domain/models/workspace_governance.dart';
import 'permission_broker.dart';
import 'plugin_registry.dart';

enum PluginExecutionStatus { completed, denied, timedOut, failed }

class PluginExecutionCancelled implements Exception {
  const PluginExecutionCancelled();

  @override
  String toString() => 'Plugin execution was cancelled.';
}

class PluginExecutionCancellation {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;

  void throwIfCancelled() {
    if (_cancelled) throw const PluginExecutionCancelled();
  }
}

class PluginExecutionResult {
  final PluginExecutionStatus status;
  final Map<String, dynamic> payload;
  final String? error;
  final Duration elapsed;

  const PluginExecutionResult({
    required this.status,
    this.payload = const {},
    this.error,
    this.elapsed = Duration.zero,
  });

  bool get succeeded => status == PluginExecutionStatus.completed;
}

class PluginRuntimeContext {
  final String pluginId;
  final PluginManifest manifest;
  final PluginRegistry registry;
  final PluginExecutionCancellation cancellation;
  final PermissionBroker? permissionBroker;

  PluginRuntimeContext({
    required this.pluginId,
    required this.manifest,
    required this.registry,
    PluginExecutionCancellation? cancellation,
    this.permissionBroker,
  }) : cancellation = cancellation ?? PluginExecutionCancellation();

  /// Checks a brokered capability synchronously. Fails closed when no
  /// [permissionBroker] is attached.
  PermissionDecision checkPermission(
    PermissionScope scope, {
    String? resource,
    String reason = '',
  }) {
    cancellation.throwIfCancelled();
    final broker = permissionBroker;
    if (broker == null) {
      return PermissionDecision(
        kind: PermissionDecisionKind.denied,
        subjectId: pluginId,
        scope: scope,
        resource: resource,
        reason: 'No PermissionBroker configured (fail-closed).',
        decidedAt: DateTime.now().toUtc(),
      );
    }
    return broker.checkSync(
      pluginId,
      scope,
      resource: resource,
      reason: reason,
    );
  }

  /// Requests a brokered capability (invoking any interactive approval handler).
  /// Fails closed when no [permissionBroker] is attached.
  Future<PermissionDecision> requestPermission(
    PermissionScope scope, {
    String? resource,
    String reason = '',
  }) async {
    cancellation.throwIfCancelled();
    final broker = permissionBroker;
    if (broker == null) {
      return PermissionDecision(
        kind: PermissionDecisionKind.denied,
        subjectId: pluginId,
        scope: scope,
        resource: resource,
        reason: 'No PermissionBroker configured (fail-closed).',
        decidedAt: DateTime.now().toUtc(),
      );
    }
    return broker.request(pluginId, scope, resource: resource, reason: reason);
  }

  bool reserveStorage(int bytes) {
    cancellation.throwIfCancelled();
    if (permissionBroker != null &&
        permissionBroker!
            .checkSync(
              pluginId,
              PermissionScope.workspaceWrite,
              reason: 'Plugin storage reservation ($bytes bytes)',
            )
            .isDenied) {
      return false;
    }
    return registry.reserveStorage(pluginId, bytes);
  }

  bool admitNetworkRequest({String? host}) {
    cancellation.throwIfCancelled();
    if (permissionBroker != null &&
        permissionBroker!
            .checkSync(
              pluginId,
              PermissionScope.network,
              resource: host,
              reason: 'Plugin network request',
            )
            .isDenied) {
      return false;
    }
    return registry.admitNetworkRequest(pluginId);
  }

  bool subscribeEvent(PluginEventType event) {
    cancellation.throwIfCancelled();
    if (permissionBroker != null &&
        permissionBroker!
            .checkSync(
              pluginId,
              PermissionScope.canvasRead,
              reason: 'Plugin subscribe event ${event.name}',
            )
            .isDenied) {
      return false;
    }
    return registry.subscribeEvent(pluginId, event);
  }

  bool canReadEvent(PluginEventType event) {
    cancellation.throwIfCancelled();
    if (permissionBroker != null &&
        permissionBroker!
            .checkSync(
              pluginId,
              PermissionScope.canvasRead,
              reason: 'Plugin read event ${event.name}',
            )
            .isDenied) {
      return false;
    }
    return registry.canReadEvent(pluginId, event);
  }

  void throwIfCancelled() => cancellation.throwIfCancelled();
}

typedef PluginCommandHandler =
    FutureOr<Map<String, dynamic>> Function(PluginRuntimeContext context);

class PluginRuntimeHost {
  final PluginRegistry registry;
  final DateTime Function() clock;
  final PermissionBroker? permissionBroker;

  PluginRuntimeHost(
    this.registry, {
    DateTime Function()? clock,
    this.permissionBroker,
  }) : clock = clock ?? DateTime.now;

  /// Maps a [PluginCommandType] to its required [PermissionScope].
  static PermissionScope scopeForCommand(PluginCommandType type) =>
      switch (type) {
        PluginCommandType.createNode ||
        PluginCommandType.updateNode ||
        PluginCommandType.deleteNode => PermissionScope.canvasWrite,
        PluginCommandType.exportDocument => PermissionScope.canvasRead,
      };

  Future<PluginExecutionResult> execute(
    String pluginId,
    PluginCommand command, {
    required PluginCommandHandler handler,
    PermissionScope? requiredScope,
    String? resource,
  }) async {
    final startedAt = clock().toUtc();
    final registration = registry.find(pluginId);
    if (registration == null || !registry.admitCommand(pluginId, command)) {
      return PluginExecutionResult(
        status: PluginExecutionStatus.denied,
        error: 'Plugin is not enabled or command permission is missing.',
        elapsed: clock().toUtc().difference(startedAt),
      );
    }

    final broker = permissionBroker;
    if (broker != null) {
      final scope = requiredScope ?? scopeForCommand(command.type);
      final decision = await broker.request(
        pluginId,
        scope,
        resource: resource,
        reason: 'Execute plugin command ${command.type.name}',
      );
      if (decision.isDenied) {
        return PluginExecutionResult(
          status: PluginExecutionStatus.denied,
          error:
              'Permission broker denied ${scope.name} for $pluginId: ${decision.reason}',
          elapsed: clock().toUtc().difference(startedAt),
        );
      }
    }

    final timeout = Duration(
      milliseconds: registration.manifest.sandboxLimits.maxExecutionMillis,
    );
    final cancellation = PluginExecutionCancellation();
    final cancellationTimer = Timer(timeout, cancellation.cancel);
    try {
      final payload = await Future<Map<String, dynamic>>.sync(
        () => handler(
          PluginRuntimeContext(
            pluginId: pluginId,
            manifest: registration.manifest,
            registry: registry,
            cancellation: cancellation,
            permissionBroker: broker,
          ),
        ),
      ).timeout(timeout);
      cancellation.throwIfCancelled();
      return PluginExecutionResult(
        status: PluginExecutionStatus.completed,
        payload: Map<String, dynamic>.unmodifiable(payload),
        elapsed: clock().toUtc().difference(startedAt),
      );
    } on TimeoutException {
      cancellation.cancel();
      return PluginExecutionResult(
        status: PluginExecutionStatus.timedOut,
        error: 'Plugin execution exceeded ${timeout.inMilliseconds} ms.',
        elapsed: clock().toUtc().difference(startedAt),
      );
    } on PluginExecutionCancelled {
      // A cooperative handler may observe the cancellation timer before the
      // Future.timeout callback wins the race. Both outcomes are the same
      // bounded execution result, not a plugin failure.
      return PluginExecutionResult(
        status: PluginExecutionStatus.timedOut,
        error: 'Plugin execution exceeded ${timeout.inMilliseconds} ms.',
        elapsed: clock().toUtc().difference(startedAt),
      );
    } catch (error) {
      return PluginExecutionResult(
        status: PluginExecutionStatus.failed,
        error: '$error',
        elapsed: clock().toUtc().difference(startedAt),
      );
    } finally {
      cancellationTimer.cancel();
    }
  }
}
