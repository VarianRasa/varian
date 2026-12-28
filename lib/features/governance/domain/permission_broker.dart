import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

/// Scoped capability categories enforced by [PermissionBroker] (Stacki Phase 6).
enum PermissionScope {
  canvasRead,
  canvasWrite,
  workspaceRead,
  workspaceWrite,
  network,
  processExec,
}

/// Binary outcome of a permission check or interactive approval request.
enum PermissionDecisionKind { granted, denied }

/// Request context passed to an interactive [PermissionApprovalHandler].
@immutable
class PermissionRequest {
  final String subjectId;
  final PermissionScope scope;
  final String? resource;
  final String reason;
  final DateTime requestedAt;

  const PermissionRequest({
    required this.subjectId,
    required this.scope,
    this.resource,
    this.reason = '',
    required this.requestedAt,
  });
}

/// Interactive decision returned by a [PermissionApprovalHandler].
@immutable
class PermissionApprovalOutcome {
  final bool approved;
  final Duration? ttl;
  final bool persistGrant;
  final String? resourcePrefix;
  final String? reason;

  const PermissionApprovalOutcome({
    required this.approved,
    this.ttl,
    this.persistGrant = true,
    this.resourcePrefix,
    this.reason,
  });

  const PermissionApprovalOutcome.approve({
    this.ttl,
    this.persistGrant = true,
    this.resourcePrefix,
    this.reason,
  }) : approved = true;

  const PermissionApprovalOutcome.deny({this.reason})
    : approved = false,
      ttl = null,
      persistGrant = false,
      resourcePrefix = null;
}

/// Interactive callback invoked when a subject lacks an active grant.
typedef PermissionApprovalHandler =
    FutureOr<PermissionApprovalOutcome> Function(PermissionRequest request);

/// Scoped capability grant issued to a subject (plugin, tool, or automation).
@immutable
class PermissionGrant {
  final String id;
  final String subjectId;
  final PermissionScope scope;

  /// Optional resource prefix constraint (e.g. `src/components/` or host).
  /// When null, the grant applies to the entire [scope] for [subjectId].
  final String? resourcePrefix;
  final DateTime grantedAt;
  final DateTime? expiresAt;
  final String grantedBy;
  final bool revoked;
  final DateTime? revokedAt;
  final String? revocationReason;

  const PermissionGrant({
    required this.id,
    required this.subjectId,
    required this.scope,
    this.resourcePrefix,
    required this.grantedAt,
    this.expiresAt,
    this.grantedBy = 'user',
    this.revoked = false,
    this.revokedAt,
    this.revocationReason,
  });

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !now.toUtc().isBefore(expiresAt!.toUtc());

  bool isActiveAt(DateTime now) => !revoked && !isExpiredAt(now);

  bool matches({
    required String subjectId,
    required PermissionScope scope,
    String? resource,
    required DateTime now,
  }) {
    if (this.subjectId != subjectId || this.scope != scope) return false;
    if (!isActiveAt(now)) return false;
    final prefix = resourcePrefix;
    if (prefix == null || prefix.isEmpty) return true;
    if (resource == null || resource.isEmpty) return false;
    final normPrefix = prefix.replaceAll('\\', '/');
    final normResource = resource.replaceAll('\\', '/');
    return normResource == normPrefix ||
        normResource.startsWith(
          normPrefix.endsWith('/') ? normPrefix : '$normPrefix/',
        );
  }

  PermissionGrant revokeAt(DateTime timestamp, {String reason = 'Revoked'}) =>
      PermissionGrant(
        id: id,
        subjectId: subjectId,
        scope: scope,
        resourcePrefix: resourcePrefix,
        grantedAt: grantedAt,
        expiresAt: expiresAt,
        grantedBy: grantedBy,
        revoked: true,
        revokedAt: timestamp.toUtc(),
        revocationReason: reason,
      );
}

/// Result of checking or requesting a permission from [PermissionBroker].
@immutable
class PermissionDecision {
  final PermissionDecisionKind kind;
  final String subjectId;
  final PermissionScope scope;
  final String? resource;
  final String reason;
  final PermissionGrant? grant;
  final DateTime decidedAt;

  const PermissionDecision({
    required this.kind,
    required this.subjectId,
    required this.scope,
    this.resource,
    required this.reason,
    this.grant,
    required this.decidedAt,
  });

  bool get isAllowed => kind == PermissionDecisionKind.granted;
  bool get isDenied => kind == PermissionDecisionKind.denied;
}

/// Single immutable record in [PermissionBroker.auditTrail].
@immutable
class PermissionAuditEntry {
  final DateTime timestamp;
  final String action;
  final String subjectId;
  final PermissionScope? scope;
  final String? resource;
  final bool allowed;
  final String reason;
  final String? grantId;

  const PermissionAuditEntry({
    required this.timestamp,
    required this.action,
    required this.subjectId,
    this.scope,
    this.resource,
    required this.allowed,
    required this.reason,
    this.grantId,
  });
}

/// Fail-closed, deny-by-default capability broker for plugins and tools
/// (Stacki Phase 6).
///
/// - Any subject without an active, non-revoked, non-expired grant is denied.
/// - Interactive approval is opt-in via [approvalHandler]; exceptions thrown by
///   the callback fail closed to [PermissionDecisionKind.denied].
/// - Every grant, check, approval, denial, and revocation is recorded in a
///   bounded FIFO [auditTrail].
class PermissionBroker {
  final PermissionApprovalHandler? approvalHandler;
  final DateTime Function() clock;
  final int maxAuditEntries;

  final List<PermissionGrant> _grants = [];
  final Queue<PermissionAuditEntry> _auditTrail = Queue<PermissionAuditEntry>();
  int _grantSequence = 0;

  PermissionBroker({
    this.approvalHandler,
    DateTime Function()? clock,
    this.maxAuditEntries = 500,
  }) : clock = clock ?? DateTime.now {
    if (maxAuditEntries < 1) {
      throw ArgumentError.value(
        maxAuditEntries,
        'maxAuditEntries',
        'Must be at least 1.',
      );
    }
  }

  List<PermissionGrant> get allGrants => List.unmodifiable(_grants);

  List<PermissionGrant> activeGrantsFor(String subjectId) {
    final now = clock().toUtc();
    return List.unmodifiable([
      for (final g in _grants)
        if (g.subjectId == subjectId && g.isActiveAt(now)) g,
    ]);
  }

  List<PermissionAuditEntry> get auditTrail => List.unmodifiable(_auditTrail);

  /// Explicitly grants [scope] to [subjectId].
  PermissionGrant grant({
    required String subjectId,
    required PermissionScope scope,
    String? resourcePrefix,
    Duration? ttl,
    String grantedBy = 'user',
    String reason = 'Explicit permission grant',
  }) {
    final cleanedSubject = subjectId.trim();
    if (cleanedSubject.isEmpty) {
      throw ArgumentError.value(subjectId, 'subjectId', 'Must not be empty.');
    }
    if (ttl != null && ttl <= Duration.zero) {
      throw ArgumentError.value(ttl, 'ttl', 'TTL must be positive.');
    }
    final now = clock().toUtc();
    final created = PermissionGrant(
      id: 'grant-${++_grantSequence}',
      subjectId: cleanedSubject,
      scope: scope,
      resourcePrefix: resourcePrefix?.trim().isEmpty == true
          ? null
          : resourcePrefix?.trim(),
      grantedAt: now,
      expiresAt: ttl != null ? now.add(ttl) : null,
      grantedBy: grantedBy,
    );
    _grants.add(created);
    _recordAudit(
      timestamp: now,
      action: 'grant',
      subjectId: cleanedSubject,
      scope: scope,
      resource: created.resourcePrefix,
      allowed: true,
      reason: reason,
      grantId: created.id,
    );
    return created;
  }

  /// Revokes a specific grant by [grantId]. Returns true if an active grant was revoked.
  bool revoke(String grantId, {String reason = 'Revoked by user'}) {
    final now = clock().toUtc();
    for (var i = 0; i < _grants.length; i++) {
      final existing = _grants[i];
      if (existing.id == grantId && !existing.revoked) {
        _grants[i] = existing.revokeAt(now, reason: reason);
        _recordAudit(
          timestamp: now,
          action: 'revoke',
          subjectId: existing.subjectId,
          scope: existing.scope,
          resource: existing.resourcePrefix,
          allowed: false,
          reason: reason,
          grantId: existing.id,
        );
        return true;
      }
    }
    return false;
  }

  /// Revokes all active grants for [subjectId] (optionally filtered to [scope]).
  int revokeForSubject(
    String subjectId, {
    PermissionScope? scope,
    String reason = 'Subject grants revoked',
  }) {
    final now = clock().toUtc();
    var count = 0;
    for (var i = 0; i < _grants.length; i++) {
      final existing = _grants[i];
      if (existing.subjectId == subjectId &&
          !existing.revoked &&
          (scope == null || existing.scope == scope)) {
        _grants[i] = existing.revokeAt(now, reason: reason);
        count++;
      }
    }
    _recordAudit(
      timestamp: now,
      action: 'revokeAll',
      subjectId: subjectId,
      scope: scope,
      allowed: false,
      reason: '$reason ($count revoked)',
    );
    return count;
  }

  /// Synchronous fail-closed check against currently active grants only.
  /// Never invokes [approvalHandler].
  PermissionDecision checkSync(
    String subjectId,
    PermissionScope scope, {
    String? resource,
    String reason = '',
  }) {
    final now = clock().toUtc();
    final cleanedSubject = subjectId.trim();
    if (cleanedSubject.isEmpty) {
      final decision = PermissionDecision(
        kind: PermissionDecisionKind.denied,
        subjectId: subjectId,
        scope: scope,
        resource: resource,
        reason: 'Missing subject identifier.',
        decidedAt: now,
      );
      _recordAudit(
        timestamp: now,
        action: 'check',
        subjectId: subjectId,
        scope: scope,
        resource: resource,
        allowed: false,
        reason: decision.reason,
      );
      return decision;
    }

    final match = _findActiveGrant(
      subjectId: cleanedSubject,
      scope: scope,
      resource: resource,
      now: now,
    );
    if (match != null) {
      final decision = PermissionDecision(
        kind: PermissionDecisionKind.granted,
        subjectId: cleanedSubject,
        scope: scope,
        resource: resource,
        reason: reason.isEmpty ? 'Matched active grant ${match.id}.' : reason,
        grant: match,
        decidedAt: now,
      );
      _recordAudit(
        timestamp: now,
        action: 'check',
        subjectId: cleanedSubject,
        scope: scope,
        resource: resource,
        allowed: true,
        reason: decision.reason,
        grantId: match.id,
      );
      return decision;
    }

    final denyReason = _denyReasonFor(
      subjectId: cleanedSubject,
      scope: scope,
      resource: resource,
      now: now,
    );
    final decision = PermissionDecision(
      kind: PermissionDecisionKind.denied,
      subjectId: cleanedSubject,
      scope: scope,
      resource: resource,
      reason: denyReason,
      decidedAt: now,
    );
    _recordAudit(
      timestamp: now,
      action: 'check',
      subjectId: cleanedSubject,
      scope: scope,
      resource: resource,
      allowed: false,
      reason: denyReason,
    );
    return decision;
  }

  /// Checks active grants and, if none match, optionally consults
  /// [approvalHandler]. Fails closed if no handler is registered or if the
  /// handler throws.
  Future<PermissionDecision> request(
    String subjectId,
    PermissionScope scope, {
    String? resource,
    String reason = '',
  }) async {
    final now = clock().toUtc();
    final cleanedSubject = subjectId.trim();
    if (cleanedSubject.isEmpty) {
      return checkSync(subjectId, scope, resource: resource, reason: reason);
    }

    final existing = _findActiveGrant(
      subjectId: cleanedSubject,
      scope: scope,
      resource: resource,
      now: now,
    );
    if (existing != null) {
      return checkSync(
        cleanedSubject,
        scope,
        resource: resource,
        reason: reason,
      );
    }

    final handler = approvalHandler;
    if (handler == null) {
      return checkSync(
        cleanedSubject,
        scope,
        resource: resource,
        reason: reason,
      );
    }

    PermissionApprovalOutcome outcome;
    try {
      outcome = await Future<PermissionApprovalOutcome>.sync(
        () => handler(
          PermissionRequest(
            subjectId: cleanedSubject,
            scope: scope,
            resource: resource,
            reason: reason,
            requestedAt: now,
          ),
        ),
      );
    } catch (error) {
      final decidedAt = clock().toUtc();
      final errReason = 'Approval handler failed closed: $error';
      _recordAudit(
        timestamp: decidedAt,
        action: 'interactiveDeny',
        subjectId: cleanedSubject,
        scope: scope,
        resource: resource,
        allowed: false,
        reason: errReason,
      );
      return PermissionDecision(
        kind: PermissionDecisionKind.denied,
        subjectId: cleanedSubject,
        scope: scope,
        resource: resource,
        reason: errReason,
        decidedAt: decidedAt,
      );
    }

    final decidedAt = clock().toUtc();
    if (!outcome.approved) {
      final denyReason = outcome.reason?.trim().isNotEmpty == true
          ? outcome.reason!.trim()
          : 'Denied by interactive approval handler.';
      _recordAudit(
        timestamp: decidedAt,
        action: 'interactiveDeny',
        subjectId: cleanedSubject,
        scope: scope,
        resource: resource,
        allowed: false,
        reason: denyReason,
      );
      return PermissionDecision(
        kind: PermissionDecisionKind.denied,
        subjectId: cleanedSubject,
        scope: scope,
        resource: resource,
        reason: denyReason,
        decidedAt: decidedAt,
      );
    }

    PermissionGrant? createdGrant;
    if (outcome.persistGrant) {
      createdGrant = PermissionGrant(
        id: 'grant-${++_grantSequence}',
        subjectId: cleanedSubject,
        scope: scope,
        resourcePrefix: outcome.resourcePrefix ?? resource,
        grantedAt: decidedAt,
        expiresAt: outcome.ttl != null && outcome.ttl! > Duration.zero
            ? decidedAt.add(outcome.ttl!)
            : null,
        grantedBy: 'interactive',
      );
      _grants.add(createdGrant);
    }

    final allowReason = outcome.reason?.trim().isNotEmpty == true
        ? outcome.reason!.trim()
        : 'Approved interactively.';
    _recordAudit(
      timestamp: decidedAt,
      action: 'interactiveApprove',
      subjectId: cleanedSubject,
      scope: scope,
      resource: resource,
      allowed: true,
      reason: allowReason,
      grantId: createdGrant?.id,
    );
    return PermissionDecision(
      kind: PermissionDecisionKind.granted,
      subjectId: cleanedSubject,
      scope: scope,
      resource: resource,
      reason: allowReason,
      grant: createdGrant,
      decidedAt: decidedAt,
    );
  }

  PermissionGrant? _findActiveGrant({
    required String subjectId,
    required PermissionScope scope,
    String? resource,
    required DateTime now,
  }) {
    for (var i = _grants.length - 1; i >= 0; i--) {
      final candidate = _grants[i];
      if (candidate.matches(
        subjectId: subjectId,
        scope: scope,
        resource: resource,
        now: now,
      )) {
        return candidate;
      }
    }
    return null;
  }

  String _denyReasonFor({
    required String subjectId,
    required PermissionScope scope,
    String? resource,
    required DateTime now,
  }) {
    final related = [
      for (final g in _grants)
        if (g.subjectId == subjectId && g.scope == scope) g,
    ];
    if (related.isEmpty) {
      return 'No active grant for ${scope.name} (deny-by-default).';
    }
    if (related.any((g) => g.revoked)) {
      return 'Grant for ${scope.name} was revoked.';
    }
    if (related.any((g) => g.isExpiredAt(now))) {
      return 'Grant for ${scope.name} has expired.';
    }
    if (resource != null && resource.isNotEmpty) {
      return 'No active grant covers resource "$resource" for ${scope.name}.';
    }
    return 'No active grant for ${scope.name}.';
  }

  void _recordAudit({
    required DateTime timestamp,
    required String action,
    required String subjectId,
    PermissionScope? scope,
    String? resource,
    required bool allowed,
    required String reason,
    String? grantId,
  }) {
    while (_auditTrail.length >= maxAuditEntries) {
      _auditTrail.removeFirst();
    }
    _auditTrail.addLast(
      PermissionAuditEntry(
        timestamp: timestamp,
        action: action,
        subjectId: subjectId,
        scope: scope,
        resource: resource,
        allowed: allowed,
        reason: reason,
        grantId: grantId,
      ),
    );
  }
}
