import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/document.dart';
import '../domain/publish_failure.dart';
import '../domain/published_snapshot.dart';
import '../domain/publishing_destination.dart';

typedef PublishedSnapshotCallback =
    Future<String?> Function(PublishedSnapshot snapshot);

/// Sentinel picker value for "create a new destination".
const String _newDestinationValue = '__new__';

class PublishedSnapshotDialog extends StatefulWidget {
  final CanvasDocument document;
  final String publishedBy;

  /// The most recent snapshot in the destination this dialog was opened
  /// for, if any. Kept for backward-compatible callers; when
  /// [existingSnapshots] is provided it takes precedence.
  final PublishedSnapshot? existingSnapshot;

  /// Latest known snapshot per destination, used to seed the destination
  /// picker and the per-destination version counter. Destinations the
  /// caller knows about (e.g. from the server registry) can be offered
  /// even before their first snapshot exists.
  final Map<PublishingDestinationId, PublishedSnapshot?> existingSnapshots;
  final PublishedSnapshotCallback onPublish;

  const PublishedSnapshotDialog({
    required this.document,
    required this.publishedBy,
    required this.onPublish,
    this.existingSnapshot,
    this.existingSnapshots = const {},
    super.key,
  });

  @override
  State<PublishedSnapshotDialog> createState() =>
      _PublishedSnapshotDialogState();
}

class _PublishedSnapshotDialogState extends State<PublishedSnapshotDialog> {
  late PublishedAccess _access;
  late PublishedDownloadPolicy _downloadPolicy;
  late String _expiry;
  late bool _embedEnabled;
  late bool _watermarkEnabled;
  final _passwordController = TextEditingController();
  final _newDestinationController = TextEditingController();
  bool _busy = false;
  String? _error;
  PublishedSnapshot? _published;
  String? _shareLink;
  late String _destinationSelection;
  late PublishingDestinationId _destination;

  /// Destinations offered in the picker: production always, plus every
  /// destination the caller knows about (existing snapshots and any
  /// registry-known ids passed with a null snapshot).
  late List<PublishingDestinationId> _destinations;

  /// Latest snapshot per destination, for the version counter.
  late Map<PublishingDestinationId, PublishedSnapshot> _latestByDestination;

  /// Settings seed for the destination the dialog opens on. Only a
  /// snapshot belonging to that destination may seed the form — another
  /// destination's access/expiry/embed settings must never bleed across.
  PublishedSnapshot? _seedFor(PublishingDestinationId destination) {
    // The snapshot's own destinationId is authoritative — never the map
    // key it arrived under caller-side. A snapshot stored under a key
    // that disagrees with its destinationId is quarantined (treated as
    // absent): it must not seed any destination's settings, and (via
    // _latestByDestination below) must not seed any version counter.
    final snapshot = widget.existingSnapshots[destination];
    if (snapshot != null && snapshot.destinationId == destination) {
      return snapshot;
    }
    final legacy = widget.existingSnapshot;
    if (legacy != null && legacy.destinationId == destination) {
      return legacy;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final initialDestination = _initialDestination();
    final existing = _seedFor(initialDestination);
    _access = existing?.access ?? PublishedAccess.link;
    _downloadPolicy =
        existing?.downloadPolicy ?? PublishedDownloadPolicy.allowed;
    _expiry = _expiryValue(existing?.expiresAt);
    _embedEnabled = existing?.embedEnabled ?? false;
    _watermarkEnabled = existing?.watermarkEnabled ?? false;

    final destinations = <PublishingDestinationId>{
      PublishingDestinationId.production,
    };
    final latest = <PublishingDestinationId, PublishedSnapshot>{};
    // Latest-by-destination is keyed by snapshot.destinationId — the one
    // consistent source — never by the caller-supplied map key. A map
    // entry whose key disagrees with its snapshot's destinationId is
    // quarantined: the key stays offered (registry-known destination),
    // the snapshot still says which destination it truly belongs to,
    // but the mismatched pair contributes no latest snapshot, so it
    // can neither seed settings nor inflate a version counter.
    for (final entry in widget.existingSnapshots.entries) {
      destinations.add(entry.key);
      final snapshot = entry.value;
      if (snapshot != null) {
        destinations.add(snapshot.destinationId);
        if (snapshot.destinationId == entry.key &&
            !latest.containsKey(snapshot.destinationId)) {
          latest[snapshot.destinationId] = snapshot;
        }
      }
    }
    final legacy = widget.existingSnapshot;
    if (legacy != null) {
      destinations.add(legacy.destinationId);
      latest.putIfAbsent(legacy.destinationId, () => legacy);
    }
    _destinations = destinations.toList();
    _latestByDestination = latest;
    _destination = initialDestination;
    _destinationSelection = _destination.value;
  }

  /// The destination the dialog opens on: the selected destination's own
  /// snapshot when there is one, else the legacy snapshot's destination,
  /// else production (including registry-known ids that have no snapshot
  /// yet — their settings start from defaults, never from another
  /// destination's snapshot).
  PublishingDestinationId _initialDestination() {
    for (final snapshot in widget.existingSnapshots.values) {
      if (snapshot != null) return snapshot.destinationId;
    }
    return widget.existingSnapshot?.destinationId ??
        PublishingDestinationId.production;
  }

  void _reseedForDestination(PublishingDestinationId destination) {
    final seed = _seedFor(destination);
    _access = seed?.access ?? PublishedAccess.link;
    _downloadPolicy = seed?.downloadPolicy ?? PublishedDownloadPolicy.allowed;
    _expiry = _expiryValue(seed?.expiresAt);
    _embedEnabled = seed?.embedEnabled ?? false;
    _watermarkEnabled = seed?.watermarkEnabled ?? false;
  }

  bool get _creatingNewDestination =>
      _destinationSelection == _newDestinationValue;

  String _destinationLabel(PublishingDestinationId destination) {
    if (destination.isProduction) return 'Production (default)';
    final pretty = destination.value
        .split(RegExp(r'[-_]'))
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
    return pretty.isEmpty
        ? destination.value
        : '$pretty (${destination.value})';
  }

  String? get _embedLink {
    final link = _shareLink;
    if (link == null || link.isEmpty || !_embedEnabled) return null;
    final uri = Uri.tryParse(link);
    if (uri == null) return null;
    return uri
        .replace(queryParameters: {...uri.queryParameters, 'embed': '1'})
        .toString();
  }

  Future<void> _copyEmbedLink() async {
    final link = _embedLink;
    if (link == null || link.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) {
      showUiToast(
        context,
        'Embed link copied.',
        variant: UiToastVariant.success,
      );
    }
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _newDestinationController.dispose();
    super.dispose();
  }

  String _expiryValue(DateTime? expiresAt) {
    if (expiresAt == null) return 'never';
    final remaining = expiresAt.difference(DateTime.now());
    if (remaining <= const Duration(hours: 2)) return '1h';
    if (remaining <= const Duration(days: 2)) return '1d';
    return '7d';
  }

  DateTime? _expiresAt() => switch (_expiry) {
    '1h' => DateTime.now().add(const Duration(hours: 1)),
    '1d' => DateTime.now().add(const Duration(days: 1)),
    '7d' => DateTime.now().add(const Duration(days: 7)),
    _ => null,
  };

  String _accessLabel(PublishedAccess value) => switch (value) {
    PublishedAccess.link => 'Anyone with the link',
    PublishedAccess.password => 'Password protected',
    PublishedAccess.private => 'Private / unpublished to viewers',
  };

  String _downloadLabel(PublishedDownloadPolicy value) => switch (value) {
    PublishedDownloadPolicy.allowed => 'Downloads allowed',
    PublishedDownloadPolicy.disabled => 'Downloads disabled',
    PublishedDownloadPolicy.exportOnly => 'Export only',
  };

  Future<void> _publish() async {
    final password = _passwordController.text.trim();
    if (_access == PublishedAccess.password && password.isEmpty) {
      setState(() => _error = 'Password is required for protected snapshots.');
      return;
    }

    // Resolve the destination before any publish attempt. A new custom
    // destination is validated locally first; the server re-checks the
    // ≤10 limit and the id format under its row lock.
    PublishingDestinationId destination = _destination;
    if (_creatingNewDestination) {
      final parsed = PublishingDestinationId.tryParse(
        _newDestinationController.text,
      );
      if (parsed is PublishingDestinationParseFailure) {
        setState(
          () => _error = switch (parsed.failure) {
            PublishingDestinationFailure.empty =>
              'Enter a name for the new destination.',
            PublishingDestinationFailure.tooLong =>
              'Destination names can be at most 64 characters.',
            PublishingDestinationFailure.invalidCharacters =>
              'Destination names use lowercase letters, digits, "-" and "_", and must not start with "-" or "_".',
            PublishingDestinationFailure.duplicate =>
              'That destination already exists.',
            PublishingDestinationFailure.limitExceeded =>
              'This project already has the maximum of 10 publishing destinations.',
          },
        );
        return;
      }
      destination = (parsed as PublishingDestinationParseSuccess).id;
      final offered = {..._destinations, destination};
      final failure = PublishingDestinationLimits.validateOffered(offered);
      if (failure != null) {
        setState(
          () => _error = failure == PublishingDestinationFailure.duplicate
              ? 'That destination already exists.'
              : 'This project already has the maximum of 10 publishing destinations.',
        );
        return;
      }
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    // Version counts from the resolved destination only: a brand-new
    // destination always starts at v1, and a picker selection that has
    // not been applied to _destination yet (creating-new flow) can never
    // borrow another destination's counter.
    final nextVersion = (_latestByDestination[destination]?.version ?? 0) + 1;

    final snapshot = PublishedSnapshot.publish(
      widget.document,
      publishedBy: widget.publishedBy,
      version: nextVersion,
      expiresAt: _expiresAt(),
      access: _access,
      downloadPolicy: _downloadPolicy,
      embedEnabled: _embedEnabled,
      watermarkEnabled: _watermarkEnabled,
      password: password.isEmpty ? null : password,
      destinationId: destination,
    );

    try {
      final shareLink = await widget.onPublish(snapshot);
      if (!mounted) return;
      setState(() {
        _published = snapshot;
        _shareLink = shareLink;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      // Raw exception text must NEVER reach the UI: server/transport
      // errors can embed internal URLs, tokens, or provider detail.
      // Named failures show their stable kind message; everything else
      // shows a static generic line. The raw error goes to debug log
      // only, where it cannot be rendered to the user.
      debugPrint('[PublishedSnapshotDialog] publish failed: $error');
      setState(() {
        _busy = false;
        _error = switch (error) {
          PublishFailure failure => failure.message,
          _ =>
            'Publishing failed unexpectedly. Nothing was published '
                'to the server; check your connection and try again.',
        };
      });
    }
  }

  Future<void> _copyLink() async {
    final link = _shareLink;
    if (link == null || link.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) {
      showUiToast(
        context,
        'Share link copied.',
        variant: UiToastVariant.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final published = _published;
    final embedLink = _embedLink;
    final tokens = context.appTokens;
    final maxWidth = AppResponsive.dialogWidth(context, preferred: 620);
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 680);
    return UiDialog(
      key: const ValueKey('published-snapshot-dialog'),
      semanticsLabel: 'Publish immutable snapshot',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: 'Publish Snapshot',
                subtitle:
                    'Freeze the current canvas as an immutable version. Future edits do not change this snapshot.',
                icon: LucideIcons.circleArrowUp,
                closeTooltip: 'Close publish snapshot',
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: AppSpacing.xs),
                      UiSelect<String>(
                        key: const ValueKey('published-destination'),
                        label: 'Destination',
                        items: {
                          for (final destination in _destinations)
                            _destinationLabel(destination): destination.value,
                          'New destination…': _newDestinationValue,
                        },
                        value: _destinationSelection,
                        enabled: !_busy,
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() {
                            _destinationSelection = value;
                            if (value != _newDestinationValue) {
                              _destination = PublishingDestinationId.validated(
                                value,
                              );
                              _reseedForDestination(_destination);
                            }
                          });
                        },
                      ),
                      if (_creatingNewDestination) ...[
                        const SizedBox(height: AppSpacing.md),
                        UiTextField(
                          key: const ValueKey('published-new-destination'),
                          controller: _newDestinationController,
                          label: 'New destination name',
                          enabled: !_busy,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      UiSelect<PublishedAccess>(
                        key: const ValueKey('published-access'),
                        label: 'Access',
                        items: {
                          for (final value in PublishedAccess.values)
                            _accessLabel(value): value,
                        },
                        value: _access,
                        enabled: !_busy,
                        onChanged: (value) {
                          if (value != null) setState(() => _access = value);
                        },
                      ),
                      if (_access == PublishedAccess.password) ...[
                        const SizedBox(height: AppSpacing.md),
                        UiTextField(
                          key: const ValueKey('published-password'),
                          controller: _passwordController,
                          label: 'Password',
                          prefix: const Icon(LucideIcons.lock),
                          obscureText: true,
                          enabled: !_busy,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      UiSelect<String>(
                        key: const ValueKey('published-expiry'),
                        label: 'Expiry',
                        items: const {
                          'Never': 'never',
                          '1 hour': '1h',
                          '1 day': '1d',
                          '7 days': '7d',
                        },
                        value: _expiry,
                        enabled: !_busy,
                        onChanged: (value) {
                          if (value != null) setState(() => _expiry = value);
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      UiSelect<PublishedDownloadPolicy>(
                        key: const ValueKey('published-download-policy'),
                        label: 'Download policy',
                        items: {
                          for (final value in PublishedDownloadPolicy.values)
                            _downloadLabel(value): value,
                        },
                        value: _downloadPolicy,
                        enabled: !_busy,
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _downloadPolicy = value);
                          }
                        },
                      ),
                      UiSwitch(
                        key: const ValueKey('published-embed'),
                        label: const Text('Allow embed'),
                        value: _embedEnabled,
                        onChange: _busy
                            ? null
                            : (value) => setState(() => _embedEnabled = value),
                      ),
                      UiSwitch(
                        key: const ValueKey('published-watermark'),
                        label: const Text('Show watermark'),
                        value: _watermarkEnabled,
                        onChange: _busy
                            ? null
                            : (value) =>
                                  setState(() => _watermarkEnabled = value),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: tokens.danger),
                          ),
                        ),
                      ],
                      if (published != null) ...[
                        const SizedBox(height: AppSpacing.lg),
                        UiSurface(
                          color: tokens.panelElevated,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Published v${published.version}',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                published.access == PublishedAccess.private
                                    ? 'Private snapshot saved. No viewer link was created.'
                                    : _shareLink == null
                                    ? 'Snapshot saved locally. Sign in and configure Supabase to create a viewer link.'
                                    : 'Viewer link points to this immutable snapshot.',
                                style: style.bodyTextStyle,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              SelectableText(
                                'Content hash: ${published.contentHash}',
                              ),
                              if (_shareLink != null) ...[
                                const SizedBox(height: AppSpacing.sm),
                                SelectableText(_shareLink!),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: UiButton(
                                    onPressed: _copyLink,
                                    variant: UiButtonVariant.ghost,
                                    prefix: const Icon(
                                      LucideIcons.copy,
                                      size: 16,
                                    ),
                                    child: const Text('Copy link'),
                                  ),
                                ),
                              ],
                              if (embedLink != null) ...[
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'Embed URL',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                SelectableText(embedLink),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: UiButton(
                                    key: const ValueKey('copy-embed-link'),
                                    onPressed: _copyEmbedLink,
                                    variant: UiButtonVariant.ghost,
                                    prefix: const Icon(
                                      LucideIcons.code,
                                      size: 16,
                                    ),
                                    child: const Text('Copy embed link'),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(dialogContext).pop(),
                    child: const Text('Close'),
                  ),
                  UiButton(
                    key: const ValueKey('publish-snapshot-button'),
                    onPressed: _busy ? null : _publish,
                    prefix: _busy
                        ? const UiProgressIndicator(
                            semanticsLabel: 'Publishing snapshot',
                            size: 16,
                          )
                        : const Icon(LucideIcons.circleArrowUp, size: 16),
                    child: Text(
                      published == null ? 'Publish' : 'Publish new version',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
