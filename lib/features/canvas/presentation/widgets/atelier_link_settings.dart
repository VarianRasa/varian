import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';

typedef AtelierLinkEdit = ({
  String? label,
  String destination,
  bool openInNewTab,
});

enum AtelierLinkMode { url, page, section, email, phone }

/// Detects the initial [AtelierLinkMode] from a persisted destination string.
AtelierLinkMode detectAtelierLinkMode(String destination) {
  final trimmed = destination.trim();
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('mailto:')) return AtelierLinkMode.email;
  if (lower.startsWith('tel:')) return AtelierLinkMode.phone;
  if (trimmed.startsWith('#')) return AtelierLinkMode.section;
  if (trimmed.startsWith('/') && !trimmed.startsWith('//')) {
    return AtelierLinkMode.page;
  }
  return AtelierLinkMode.url;
}

/// Editing an element only stores the target. It never fetches a preview.
Future<AtelierLinkEdit?> showAtelierLinkSettings(
  BuildContext context, {
  required String? label,
  required String destination,
  bool openInNewTab = false,
  List<String> pageSlugs = const [],
  List<String> sectionIds = const [],
}) {
  return showUiDialog<AtelierLinkEdit>(
    context: context,
    builder: (dialogContext) => _AtelierLinkSettingsDialog(
      dialogContext: dialogContext,
      label: label,
      destination: destination,
      openInNewTab: openInNewTab,
      pageSlugs: pageSlugs,
      sectionIds: sectionIds,
    ),
  );
}

class _AtelierLinkSettingsDialog extends StatefulWidget {
  final BuildContext dialogContext;
  final String? label;
  final String destination;
  final bool openInNewTab;
  final List<String> pageSlugs;
  final List<String> sectionIds;

  const _AtelierLinkSettingsDialog({
    required this.dialogContext,
    required this.label,
    required this.destination,
    required this.openInNewTab,
    required this.pageSlugs,
    required this.sectionIds,
  });

  @override
  State<_AtelierLinkSettingsDialog> createState() =>
      _AtelierLinkSettingsDialogState();
}

class _AtelierLinkSettingsDialogState
    extends State<_AtelierLinkSettingsDialog> {
  late AtelierLinkMode _mode;
  late bool _openInNewTab;
  TextEditingController? _labelController;
  late TextEditingController _destinationController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mode = detectAtelierLinkMode(widget.destination);
    _openInNewTab =
        widget.openInNewTab &&
        (_mode == AtelierLinkMode.url || _mode == AtelierLinkMode.page);
    if (widget.label != null) {
      _labelController = TextEditingController(text: widget.label);
    }
    _destinationController = TextEditingController(
      text: _initialFieldText(widget.destination, _mode),
    );
  }

  @override
  void dispose() {
    _labelController?.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  static String _initialFieldText(String destination, AtelierLinkMode mode) {
    final trimmed = destination.trim();
    final lower = trimmed.toLowerCase();
    if (mode == AtelierLinkMode.email && lower.startsWith('mailto:')) {
      return trimmed.substring('mailto:'.length);
    }
    if (mode == AtelierLinkMode.phone && lower.startsWith('tel:')) {
      return trimmed.substring('tel:'.length);
    }
    return trimmed;
  }

  List<String> get _normalizedPageSlugs {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in widget.pageSlugs) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final normalized = trimmed.startsWith('/') ? trimmed : '/$trimmed';
      if (StackiSettingsAttributes.safeLinkDestination(normalized) != null &&
          seen.add(normalized)) {
        result.add(normalized);
      }
    }
    return result;
  }

  List<String> get _normalizedSectionIds {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in widget.sectionIds) {
      final cleaned = StackiSettingsAttributes.sanitizeHtmlId(
        raw.trim().startsWith('#') ? raw.trim().substring(1) : raw,
      );
      if (cleaned.isNotEmpty && seen.add(cleaned)) {
        result.add(cleaned);
      }
    }
    return result;
  }

  bool get _supportsNewTab =>
      _mode == AtelierLinkMode.url || _mode == AtelierLinkMode.page;

  IconData get _modeIcon => switch (_mode) {
    AtelierLinkMode.url => LucideIcons.globe,
    AtelierLinkMode.page => LucideIcons.fileText,
    AtelierLinkMode.section => LucideIcons.hash,
    AtelierLinkMode.email => LucideIcons.mail,
    AtelierLinkMode.phone => LucideIcons.phone,
  };

  String get _fieldLabel => switch (_mode) {
    AtelierLinkMode.url => 'Destination',
    AtelierLinkMode.page => 'Page path',
    AtelierLinkMode.section => 'Section ID',
    AtelierLinkMode.email => 'Email address',
    AtelierLinkMode.phone => 'Phone number',
  };

  String get _fieldHint => switch (_mode) {
    AtelierLinkMode.url => 'https://example.com',
    AtelierLinkMode.page => '/about',
    AtelierLinkMode.section => '#features',
    AtelierLinkMode.email => 'hello@example.com',
    AtelierLinkMode.phone => '+1-555-0100',
  };

  String get _validationError => switch (_mode) {
    AtelierLinkMode.url =>
      'Enter an HTTP or HTTPS URL, /path, #section, mailto:, or tel:.',
    AtelierLinkMode.page => 'Enter a valid page path starting with /.',
    AtelierLinkMode.section =>
      'Enter a valid section ID (letters, numbers, - or _).',
    AtelierLinkMode.email => 'Enter a valid email address.',
    AtelierLinkMode.phone => 'Enter a valid phone number (at least 3 digits).',
  };

  String? _formatDestination(String raw) {
    if (raw.isEmpty) return '';
    switch (_mode) {
      case AtelierLinkMode.url:
        final lower = raw.toLowerCase();
        if (raw.startsWith('#') ||
            raw.startsWith('/') ||
            lower.startsWith('mailto:') ||
            lower.startsWith('tel:')) {
          return raw;
        }
        return tryNormalizeLinkUrl(raw)?.toString();
      case AtelierLinkMode.page:
        return raw.startsWith('/') ? raw : '/$raw';
      case AtelierLinkMode.section:
        return raw.startsWith('#') ? raw : '#$raw';
      case AtelierLinkMode.email:
        final stripped = raw.toLowerCase().startsWith('mailto:')
            ? raw.substring('mailto:'.length).trim()
            : raw;
        return 'mailto:$stripped';
      case AtelierLinkMode.phone:
        final stripped = raw.toLowerCase().startsWith('tel:')
            ? raw.substring('tel:'.length).trim()
            : raw;
        final compact = stripped.replaceAll(RegExp(r'\s+'), '');
        return 'tel:$compact';
    }
  }

  void _save() {
    final raw = _destinationController.text.trim();
    final formatted = _formatDestination(raw);
    final safe = formatted == null
        ? null
        : StackiSettingsAttributes.safeLinkDestination(formatted);
    if (safe == null) {
      setState(() => _error = _validationError);
      return;
    }
    final lowerSafe = safe.toLowerCase();
    final canOpenInNewTab =
        _supportsNewTab &&
        (lowerSafe.startsWith('http://') ||
            lowerSafe.startsWith('https://') ||
            (safe.startsWith('/') && !safe.startsWith('//')));
    Navigator.pop(widget.dialogContext, (
      label: _labelController?.text,
      destination: safe,
      openInNewTab: canOpenInNewTab && _openInNewTab,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final pageSlugs = _normalizedPageSlugs;
    final sectionIds = _normalizedSectionIds;

    return UiDialog(
      semanticsLabel: 'Link settings',
      builder: (context, style) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Link settings', style: style.titleTextStyle),
            if (_labelController != null) ...[
              const SizedBox(height: AppSpacing.md),
              UiTextField(
                key: const ValueKey('atelier-link-label'),
                label: 'Text',
                controller: _labelController,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            UiSelect<AtelierLinkMode>(
              key: const ValueKey('atelier-link-mode'),
              label: 'Link type',
              value: _mode,
              items: const {
                'URL': AtelierLinkMode.url,
                'Page': AtelierLinkMode.page,
                'Section': AtelierLinkMode.section,
                'Email': AtelierLinkMode.email,
                'Phone': AtelierLinkMode.phone,
              },
              onChanged: (next) {
                if (next == null || next == _mode) return;
                setState(() {
                  _mode = next;
                  _error = null;
                });
              },
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('atelier-link-destination'),
              label: _fieldLabel,
              controller: _destinationController,
              hint: _fieldHint,
              prefix: Icon(
                _modeIcon,
                size: AppIconSize.regular,
                color: tokens.textMuted,
              ),
              onChanged: (_) {
                if (_error != null) {
                  setState(() => _error = null);
                }
              },
              onSubmitted: (_) => _save(),
            ),
            if (_mode == AtelierLinkMode.page && pageSlugs.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Pages',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final slug in pageSlugs)
                    UiButton(
                      key: ValueKey('atelier-link-page-chip-$slug'),
                      variant: UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      selected: _destinationController.text.trim() == slug,
                      prefix: const Icon(
                        LucideIcons.fileText,
                        size: AppIconSize.small,
                      ),
                      onPressed: () {
                        setState(() {
                          _destinationController.text = slug;
                          _error = null;
                        });
                      },
                      child: Text(slug),
                    ),
                ],
              ),
            ],
            if (_mode == AtelierLinkMode.section && sectionIds.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Sections on this page',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final id in sectionIds)
                    UiButton(
                      key: ValueKey('atelier-link-section-chip-$id'),
                      variant: UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      selected: _destinationController.text.trim() == '#$id',
                      prefix: const Icon(
                        LucideIcons.hash,
                        size: AppIconSize.small,
                      ),
                      onPressed: () {
                        setState(() {
                          _destinationController.text = '#$id';
                          _error = null;
                        });
                      },
                      child: Text('#$id'),
                    ),
                ],
              ),
            ],
            if (_supportsNewTab) ...[
              const SizedBox(height: AppSpacing.md),
              UiSwitch(
                key: const ValueKey('atelier-link-new-tab'),
                value: _openInNewTab,
                label: const Text('Open in new tab'),
                onChange: (value) => setState(() => _openInNewTab = value),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_error!, style: TextStyle(color: tokens.danger)),
            ],
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.pop(widget.dialogContext),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('atelier-link-save'),
                  onPressed: _save,
                  child: const Text('Save link'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
