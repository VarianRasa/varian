import '../../../domain/models/workspace_governance.dart';
import '../../project_files/domain/canonical_json.dart';
import 'plugin_registry.dart';

/// Plugin lockfile (study §7 task 17, Stacki Apps discipline): a
/// pinned, reviewable record of exactly which plugins a project
/// installs — id + version + manifest digest + approved permissions.
///
/// The lockfile is the drift guard between "what a human reviewed"
/// and "what runs": [PluginLockfile.verify] compares every entry
/// against the live registry and reports drift BY NAME (missing /
/// versionChanged / digestChanged / permissionChanged / unexpected).
/// A plugin whose entry was edited to smuggle new permissions, or a
/// plugin installed without review, shows up as a named drift entry
/// instead of running silently.
///
/// Digests use the shared canonical fingerprint (same frozen rules as
/// project files and the registry's `pluginManifestDigest` input
/// shape), so a lockfile entry can be checked against the registry
/// without a second canonicalization implementation.
class PluginLockEntry {
  final String id;
  final String version;

  /// Canonical manifest fingerprint at lock time (64-hex SHA-256).
  final String digest;
  final Set<PluginPermission> approvedPermissions;

  const PluginLockEntry({
    required this.id,
    required this.version,
    required this.digest,
    required this.approvedPermissions,
  });

  /// Captures the lock-relevant facts from a registration.
  factory PluginLockEntry.fromRegistration(PluginRegistration registration) {
    return PluginLockEntry(
      id: registration.manifest.id,
      version: registration.manifest.version,
      digest: pluginManifestDigest(registration.manifest),
      approvedPermissions: Set.unmodifiable(registration.approvedPermissions),
    );
  }

  bool _samePermissions(Set<PluginPermission> other) =>
      other.length == approvedPermissions.length &&
      other.containsAll(approvedPermissions);

  Map<String, dynamic> toJson() => {
    'id': id,
    'version': version,
    'digest': digest,
    'approvedPermissions': [
      for (final permission in approvedPermissions) permission.name,
    ]..sort(),
  };

  factory PluginLockEntry.fromJson(Map<String, dynamic> json) {
    final permissions = <PluginPermission>{};
    final raw = json['approvedPermissions'];
    if (raw is List) {
      for (final value in raw) {
        final permission = PluginPermission.values
            .where((candidate) => candidate.name == value?.toString())
            .firstOrNull;
        if (permission != null) permissions.add(permission);
      }
    }
    return PluginLockEntry(
      id: json['id']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      digest: json['digest']?.toString() ?? '',
      approvedPermissions: permissions,
    );
  }
}

/// One line of drift between the lockfile and the live registry.
class PluginDrift {
  final String pluginId;

  /// 'missing' | 'versionChanged' | 'digestChanged' |
  /// 'permissionChanged' | 'unexpected'
  final String kind;
  final String detail;

  const PluginDrift({
    required this.pluginId,
    required this.kind,
    required this.detail,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PluginDrift &&
          other.pluginId == pluginId &&
          other.kind == kind &&
          other.detail == detail;

  @override
  int get hashCode => Object.hash(pluginId, kind, detail);

  @override
  String toString() => 'PluginDrift($pluginId, $kind: $detail)';
}

/// Immutable, sorted lockfile: the reviewed plugin set for a project.
class PluginLockfile {
  final List<PluginLockEntry> entries;

  PluginLockfile(List<PluginLockEntry> source) : entries = _sorted(source);

  static List<PluginLockEntry> _sorted(List<PluginLockEntry> source) {
    final copy = [...source];
    copy.sort((a, b) => a.id.compareTo(b.id));
    return List.unmodifiable(copy);
  }

  /// Locks the given registrations (id + version + digest +
  /// approved permissions), replacing any entries for the same ids.
  factory PluginLockfile.fromRegistrations(
    Iterable<PluginRegistration> registrations,
  ) {
    return PluginLockfile([
      for (final registration in registrations)
        PluginLockEntry.fromRegistration(registration),
    ]);
  }

  PluginLockEntry? entryFor(String pluginId) {
    for (final entry in entries) {
      if (entry.id == pluginId) return entry;
    }
    return null;
  }

  /// Compares this lockfile against the live [registry]. Returns
  /// every drift found, sorted by plugin id then kind (empty = in
  /// sync). A locked plugin that is no longer registered is `missing`;
  /// a registered runnable plugin with no lock entry is `unexpected`
  /// (only `enabled` registrations count: a pendingReview plugin the
  /// user has not approved yet is not drift — it is simply not locked).
  List<PluginDrift> verify(PluginRegistry registry) {
    final drift = <PluginDrift>[];
    final registeredById = {
      for (final registration in registry.registrations)
        registration.manifest.id: registration,
    };

    for (final entry in entries) {
      final registration = registeredById[entry.id];
      if (registration == null) {
        drift.add(
          PluginDrift(
            pluginId: entry.id,
            kind: 'missing',
            detail: 'Locked plugin is no longer registered.',
          ),
        );
        continue;
      }
      if (registration.manifest.version != entry.version) {
        drift.add(
          PluginDrift(
            pluginId: entry.id,
            kind: 'versionChanged',
            detail:
                'Version changed from ${entry.version} to '
                '${registration.manifest.version}.',
          ),
        );
      }
      if (pluginManifestDigest(registration.manifest) != entry.digest) {
        drift.add(
          PluginDrift(
            pluginId: entry.id,
            kind: 'digestChanged',
            detail: 'Manifest digest changed since lock.',
          ),
        );
      }
      if (!entry._samePermissions(registration.approvedPermissions)) {
        drift.add(
          PluginDrift(
            pluginId: entry.id,
            kind: 'permissionChanged',
            detail: 'Approved permissions changed since lock.',
          ),
        );
      }
    }

    for (final registration in registry.registrations) {
      if (registration.state == PluginRegistrationState.enabled &&
          entryFor(registration.manifest.id) == null) {
        drift.add(
          PluginDrift(
            pluginId: registration.manifest.id,
            kind: 'unexpected',
            detail: 'Enabled plugin is not in the lockfile.',
          ),
        );
      }
    }

    drift.sort((a, b) {
      final byId = a.pluginId.compareTo(b.pluginId);
      return byId != 0 ? byId : a.kind.compareTo(b.kind);
    });
    return drift;
  }

  /// Canonical fingerprint of the whole lockfile (for review-before-
  /// write binding: a settings plan's basis can pin this value).
  String get fingerprint => canonicalFingerprint(toJson());

  Map<String, dynamic> toJson() => {
    'entries': [for (final entry in entries) entry.toJson()],
  };

  factory PluginLockfile.fromJson(Map<String, dynamic> json) {
    final raw = json['entries'];
    return PluginLockfile([
      if (raw is List)
        for (final entry in raw)
          if (entry is Map)
            PluginLockEntry.fromJson(
              entry.map((k, v) => MapEntry(k.toString(), v)),
            ),
    ]);
  }
}
