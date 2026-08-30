import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import '../../../app/theme.dart';

import '../../../app/widgets/forui_primitives.dart';
import '../snapshot_manager.dart';

/// Displays persisted document versions and delegates all actions to its host.
///
/// This widget intentionally receives [versions] rather than reading or
/// mutating a provider. Hosts can watch [persistedVersionsProvider] and route
/// [onRestore] / [onDelete] through the existing notifier or storage seam.
class RecoveryBrowser extends StatelessWidget {
  final AsyncValue<List<DocumentSnapshotRecord>> versions;
  final FutureOr<void> Function(DocumentSnapshotRecord snapshot)? onRestore;
  final FutureOr<void> Function(DocumentSnapshotRecord snapshot)? onDelete;
  final int maxVersions;
  final String title;

  const RecoveryBrowser({
    required this.versions,
    this.onRestore,
    this.onDelete,
    this.maxVersions = 20,
    this.title = 'Recovery history',
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return versions.when(
      loading: () => const _RecoveryState(
        icon: Icons.hourglass_top_rounded,
        title: 'Loading recovery history',
        message: 'Reading saved versions from local storage…',
        progress: true,
      ),
      error: (error, _) => _RecoveryState(
        icon: Icons.error_outline_rounded,
        title: 'Recovery history unavailable',
        message: error.toString(),
        isError: true,
      ),
      data: (records) => _RecoveryData(
        title: title,
        records: records,
        maxVersions: maxVersions,
        onRestore: onRestore,
        onDelete: onDelete,
      ),
    );
  }
}

class _RecoveryState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final bool progress;
  final bool isError;

  const _RecoveryState({
    required this.icon,
    required this.title,
    required this.message,
    this.progress = false,
    this.isError = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiSurface(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (progress) ...[
            const FCircularProgress(
              size: FCircularProgressSizeVariant.sm,
              semanticsLabel: 'Loading recovery snapshots',
            ),
            const SizedBox(height: 14),
          ] else ...[
            Icon(
              icon,
              size: 32,
              color: isError ? tokens.danger : tokens.textMuted,
            ),
            const SizedBox(height: 10),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.theme.typography.body.md.copyWith(
              color: tokens.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.theme.typography.body.sm.copyWith(
              color: tokens.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecoveryData extends StatelessWidget {
  final String title;
  final List<DocumentSnapshotRecord> records;
  final int maxVersions;
  final FutureOr<void> Function(DocumentSnapshotRecord snapshot)? onRestore;
  final FutureOr<void> Function(DocumentSnapshotRecord snapshot)? onDelete;

  const _RecoveryData({
    required this.title,
    required this.records,
    required this.maxVersions,
    required this.onRestore,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const UiEmptyState(
        icon: Icons.restore_rounded,
        title: 'No saved versions',
        message: 'Saved recovery snapshots will appear here.',
      );
    }

    final ordered = records.reversed.toList(growable: false);
    return UiSurface(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: context.theme.typography.body.md.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${records.length}/$maxVersions saved',
                  semanticsLabel:
                      '${records.length} of $maxVersions recovery versions saved',
                  style: context.theme.typography.body.xs.copyWith(
                    color: context.theme.appTokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          for (var index = 0; index < ordered.length; index++) ...[
            _RecoveryRecordTile(
              snapshot: ordered[index],
              onRestore: onRestore,
              onDelete: onDelete,
            ),
            if (index < ordered.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _RecoveryRecordTile extends StatelessWidget {
  final DocumentSnapshotRecord snapshot;
  final FutureOr<void> Function(DocumentSnapshotRecord snapshot)? onRestore;
  final FutureOr<void> Function(DocumentSnapshotRecord snapshot)? onDelete;

  const _RecoveryRecordTile({
    required this.snapshot,
    required this.onRestore,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final description = snapshot.description.trim().isEmpty
        ? 'Untitled snapshot'
        : snapshot.description.trim();
    final nodeCount = snapshot.document.nodes.length;
    final edgeCount = snapshot.document.edges.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.history_rounded, size: 18, color: tokens.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.typography.body.sm.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_formatTimestamp(snapshot.timestamp)} · $nodeCount nodes · $edgeCount edges',
                  style: context.theme.typography.body.xs.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (onRestore != null)
            UiIconButton(
              icon: Icons.restore_rounded,
              tooltip: 'Restore $description',
              onPressed: () => onRestore!(snapshot),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
            ),
          if (onDelete != null)
            UiIconButton(
              icon: Icons.delete_outline_rounded,
              tooltip: 'Delete $description',
              onPressed: () => onDelete!(snapshot),
              variant: FButtonVariant.destructive,
              size: FButtonSizeVariant.sm,
            ),
        ],
      ),
    );
  }
}

String _formatTimestamp(DateTime timestamp) {
  final local = timestamp.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year}-$month-$day $hour:$minute';
}
