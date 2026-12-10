import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/media/map_location_service.dart';

class MapLocationPreview extends StatefulWidget {
  final MapPayload payload;
  final VoidCallback? onOpenMap;
  final ValueChanged<MapPayload>? onUpdatePayload;

  const MapLocationPreview({
    super.key,
    required this.payload,
    this.onOpenMap,
    this.onUpdatePayload,
  });

  @override
  State<MapLocationPreview> createState() => _MapLocationPreviewState();
}

class _MapLocationPreviewState extends State<MapLocationPreview> {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final FocusNode _descriptionFocusNode = FocusNode(
    debugLabel: 'Map location description',
  );
  final FocusNode _previewFocusNode = FocusNode(
    debugLabel: 'Map description preview',
  );
  bool _previewFocused = false;
  final MapLocationService _locationService = MapLocationService();
  bool _interactive = false;
  bool _showSearch = false;
  bool _searching = false;
  bool _editingDescription = false;
  List<MapLocationResult> _results = const [];

  @override
  void initState() {
    super.initState();
    _descriptionController.text = widget.payload.description ?? '';
    _descriptionFocusNode.addListener(_handleDescriptionFocusChange);
  }

  @override
  void dispose() {
    _descriptionFocusNode.removeListener(_handleDescriptionFocusChange);
    _descriptionFocusNode.dispose();
    _previewFocusNode.dispose();
    _descriptionController.dispose();
    _mapController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MapLocationPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextDescription = widget.payload.description ?? '';
    if (!_editingDescription &&
        _descriptionController.text != nextDescription) {
      _descriptionController.text = nextDescription;
    }
    if (!widget.payload.showDescription && _editingDescription) {
      _editingDescription = false;
    }
    if (oldWidget.payload.latitude != widget.payload.latitude ||
        oldWidget.payload.longitude != widget.payload.longitude ||
        oldWidget.payload.zoomLevel != widget.payload.zoomLevel) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mapController.move(
          LatLng(widget.payload.latitude, widget.payload.longitude),
          widget.payload.zoomLevel,
        );
      });
    }
  }

  void _handleDescriptionFocusChange() {
    if (!_descriptionFocusNode.hasFocus && _editingDescription) {
      _submitDescription();
    }
  }

  void _startEditingDescription() {
    if (widget.onUpdatePayload == null) return;
    setState(() {
      _editingDescription = true;
      _descriptionController.text = widget.payload.description ?? '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _descriptionFocusNode.requestFocus();
    });
  }

  void _submitDescription() {
    if (!_editingDescription) return;
    final trimmed = _descriptionController.text.trim();
    setState(() => _editingDescription = false);
    if (trimmed != (widget.payload.description ?? '').trim()) {
      widget.onUpdatePayload?.call(
        widget.payload.copyWith(
          description: trimmed.isEmpty ? null : trimmed,
          clearDescription: trimmed.isEmpty,
          showDescription: true,
        ),
      );
    }
  }

  void _cancelDescription() {
    setState(() {
      _editingDescription = false;
      _descriptionController.text = widget.payload.description ?? '';
    });
  }

  void _wrapSelection(String prefix, String suffix) {
    final text = _descriptionController.text;
    final selection = _descriptionController.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final selected = text.substring(start, end);
    final replacement = '$prefix$selected$suffix';
    _descriptionController.value = TextEditingValue(
      text: text.replaceRange(start, end, replacement),
      selection: TextSelection.collapsed(
        offset: start + prefix.length + selected.length,
      ),
    );
    _descriptionFocusNode.requestFocus();
  }

  void _insertBulletLine() {
    final text = _descriptionController.text;
    final selection = _descriptionController.selection;
    final offset = selection.isValid ? selection.start : text.length;
    final needsNewline = offset > 0 && text[offset - 1] != '\n';
    final insertion = '${needsNewline ? '\n' : ''}- ';
    _descriptionController.value = TextEditingValue(
      text: text.replaceRange(offset, offset, insertion),
      selection: TextSelection.collapsed(offset: offset + insertion.length),
    );
    _descriptionFocusNode.requestFocus();
  }

  Widget _buildRichDescription(String source, AppTokens tokens) {
    final baseStyle = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted, height: 1.4);
    final lines = source.split('\n');
    final spans = <InlineSpan>[];
    final tokenPattern = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`)');

    for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      var line = lines[lineIndex];
      if (line.startsWith('- ')) {
        line = '• ${line.substring(2)}';
      }
      var cursor = 0;
      for (final match in tokenPattern.allMatches(line)) {
        if (match.start > cursor) {
          spans.add(TextSpan(text: line.substring(cursor, match.start)));
        }
        final token = match.group(0)!;
        if (token.startsWith('**') && token.endsWith('**')) {
          spans.add(
            TextSpan(
              text: token.substring(2, token.length - 2),
              style: baseStyle.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.text,
              ),
            ),
          );
        } else if (token.startsWith('*') && token.endsWith('*')) {
          spans.add(
            TextSpan(
              text: token.substring(1, token.length - 1),
              style: baseStyle.copyWith(fontStyle: FontStyle.italic),
            ),
          );
        } else if (token.startsWith('`') && token.endsWith('`')) {
          spans.add(
            TextSpan(
              text: token.substring(1, token.length - 1),
              style: baseStyle.copyWith(
                fontFamily: 'monospace',
                color: tokens.accent,
              ),
            ),
          );
        }
        cursor = match.end;
      }
      if (cursor < line.length) {
        spans.add(TextSpan(text: line.substring(cursor)));
      }
      if (lineIndex < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return RichText(
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(style: baseStyle, children: spans),
    );
  }

  Widget _buildDescriptionSection(AppTokens tokens) {
    if (_editingDescription) {
      return Focus(
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            _cancelDescription();
            return KeyEventResult.handled;
          }
          final isCtrlOrMeta =
              HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed;
          if (isCtrlOrMeta &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
            _submitDescription();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                UiIconButton(
                  key: const ValueKey('map-desc-bold'),
                  icon: LucideIcons.bold,
                  tooltip: 'Bold (**text**)',
                  size: UiButtonSize.sm,
                  onPressed: () => _wrapSelection('**', '**'),
                ),
                UiIconButton(
                  key: const ValueKey('map-desc-italic'),
                  icon: LucideIcons.italic,
                  tooltip: 'Italic (*text*)',
                  size: UiButtonSize.sm,
                  onPressed: () => _wrapSelection('*', '*'),
                ),
                UiIconButton(
                  key: const ValueKey('map-desc-list'),
                  icon: LucideIcons.list,
                  tooltip: 'Bullet list (- item)',
                  size: UiButtonSize.sm,
                  onPressed: _insertBulletLine,
                ),
                const Spacer(),
                UiIconButton(
                  key: const ValueKey('map-desc-save'),
                  icon: LucideIcons.check,
                  tooltip: 'Save description (Ctrl+Enter)',
                  size: UiButtonSize.sm,
                  onPressed: _submitDescription,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            UiTextField(
              key: const Key('map-card-description-editor'),
              controller: _descriptionController,
              focusNode: _descriptionFocusNode,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              minLines: 2,
              maxLines: 5,
              hint:
                  'Tambahkan deskripsi (mendukung **bold**, *italic*, - list)...',
            ),
          ],
        ),
      );
    }

    final text = widget.payload.description?.trim() ?? '';
    final canEdit = widget.onUpdatePayload != null;
    final Widget preview;
    if (text.isEmpty) {
      preview = GestureDetector(
        key: const Key('map-card-description-placeholder'),
        behavior: HitTestBehavior.opaque,
        onTap: canEdit ? _startEditingDescription : null,
        child: Text(
          'Tambahkan deskripsi...',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: tokens.textMuted.withValues(alpha: 0.75),
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    } else {
      preview = GestureDetector(
        key: const Key('map-card-description-text'),
        behavior: HitTestBehavior.opaque,
        onTap: canEdit ? _startEditingDescription : null,
        child: _buildRichDescription(text, tokens),
      );
    }
    if (!canEdit) return preview;
    return FocusableActionDetector(
      focusNode: _previewFocusNode,
      onShowFocusHighlight: (focused) {
        if (_previewFocused != focused) {
          setState(() => _previewFocused = focused);
        }
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _startEditingDescription();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        label: 'Edit description',
        onTap: _startEditingDescription,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: _previewFocused ? tokens.selection : Colors.transparent,
              width: AppBorder.focus,
            ),
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: preview,
        ),
      ),
    );
  }

  Future<void> _runInlineSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    setState(() => _searching = true);
    try {
      final results = await _locationService.search(query);
      if (!mounted) return;
      if (results.length == 1 &&
          MapLocationService.parseGoogleMapsInput(query) != null) {
        _applyResult(results.first);
      } else {
        setState(() => _results = results);
      }
    } catch (_) {
      if (mounted) {
        showUiToast(context, 'Location search failed');
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _applyResult(MapLocationResult result) {
    final shortTitle = result.displayName.split(',').first.trim();
    final updated = widget.payload.copyWith(
      locationTitle: shortTitle.isEmpty ? result.displayName : shortTitle,
      address: result.displayName,
      latitude: result.latitude,
      longitude: result.longitude,
    );
    setState(() {
      _showSearch = false;
      _results = const [];
    });
    widget.onUpdatePayload?.call(updated);
  }

  Widget _buildInlineSearchOverlay(AppTokens tokens) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: UiTextField(
                  key: const ValueKey('inline-map-search-field'),
                  controller: _searchController,
                  hint: 'Search place or Google Maps URL',
                  autofocus: true,
                  onSubmitted: (_) => unawaited(_runInlineSearch()),
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              UiIconButton(
                icon: LucideIcons.search,
                tooltip: 'Search',
                size: UiButtonSize.sm,
                onPressed: _searching
                    ? null
                    : () => unawaited(_runInlineSearch()),
              ),
              UiIconButton(
                icon: LucideIcons.x,
                tooltip: 'Close',
                size: UiButtonSize.sm,
                onPressed: () => setState(() {
                  _showSearch = false;
                  _results = const [];
                }),
              ),
            ],
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xxs),
              child: UiLinearProgressIndicator(),
            ),
          if (_results.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 110),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _results.length,
                itemBuilder: (context, index) {
                  final item = _results[index];
                  return InkWell(
                    onTap: () => _applyResult(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: AppSpacing.xxs,
                      ),
                      child: Text(
                        item.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: tokens.text),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final payload = widget.payload;
    final hasLocation =
        payload.locationTitle.trim().isNotEmpty ||
        payload.address.trim().isNotEmpty;
    if (!hasLocation) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder),
        ),
        child: _showSearch
            ? Padding(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: _buildInlineSearchOverlay(tokens),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxHeight < 120 ||
                      constraints.maxWidth < 160) {
                    return Center(
                      child: Icon(
                        LucideIcons.mapPin,
                        size: math.max(
                          12.0,
                          math.min(
                            24.0,
                            constraints.biggest.shortestSide * 0.6,
                          ),
                        ),
                        color: tokens.accent,
                      ),
                    );
                  }
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.mapPin,
                            size: 28,
                            color: tokens.accent,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Search any place or paste Google Maps link',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: tokens.textMuted),
                          ),
                          if (widget.onUpdatePayload != null ||
                              widget.onOpenMap != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            UiButton(
                              size: UiButtonSize.sm,
                              variant: UiButtonVariant.primary,
                              onPressed: () {
                                if (widget.onUpdatePayload != null) {
                                  setState(() => _showSearch = true);
                                } else {
                                  widget.onOpenMap?.call();
                                }
                              },
                              child: const Text('Search Location'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    }

    final point = LatLng(payload.latitude, payload.longitude);
    final labelText = payload.locationTitle.trim().isEmpty
        ? payload.address
        : payload.locationTitle;
    const styles = ['street', 'satellite', 'terrain'];

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: point,
              initialZoom: payload.zoomLevel,
              interactionOptions: InteractionOptions(
                flags: _interactive
                    ? InteractiveFlag.all
                    : InteractiveFlag.none,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: MapLocationService.tileUrlForStyle(
                  payload.mapStyle,
                ),
                userAgentPackageName: 'com.example.varian',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: 32,
                    height: 32,
                    child: Icon(
                      LucideIcons.navigation,
                      color: tokens.danger,
                      size: 32,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            left: AppSpacing.xs,
            top: AppSpacing.xs,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.panelElevated.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.xxs,
                ),
                child: Text(
                  switch (payload.mapStyle) {
                    'satellite' => '© Esri',
                    'terrain' => '© OpenStreetMap contributors · OpenTopoMap',
                    _ => '© OpenStreetMap contributors',
                  },
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.text,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
            ),
          ),
          if (_showSearch)
            Positioned(
              left: AppSpacing.xs,
              right: AppSpacing.xs,
              top: AppSpacing.xs,
              child: _buildInlineSearchOverlay(tokens),
            )
          else
            Positioned(
              top: AppSpacing.xs,
              right: AppSpacing.xs,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.panelElevated.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: tokens.panelBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.onUpdatePayload != null)
                      UiIconButton(
                        icon: LucideIcons.layers,
                        tooltip: 'Switch map style (${payload.mapStyle})',
                        size: UiButtonSize.sm,
                        onPressed: () {
                          final idx = styles.indexOf(payload.mapStyle);
                          final next = styles[(idx + 1) % styles.length];
                          widget.onUpdatePayload!(
                            payload.copyWith(mapStyle: next),
                          );
                        },
                      ),
                    UiIconButton(
                      icon: _interactive ? LucideIcons.lock : LucideIcons.move,
                      tooltip: _interactive ? 'Lock map pan' : 'Pan & zoom map',
                      size: UiButtonSize.sm,
                      selected: _interactive,
                      onPressed: () =>
                          setState(() => _interactive = !_interactive),
                    ),
                    if (widget.onUpdatePayload != null ||
                        widget.onOpenMap != null)
                      UiIconButton(
                        icon: LucideIcons.search,
                        tooltip: 'Search location',
                        size: UiButtonSize.sm,
                        onPressed: () {
                          if (widget.onUpdatePayload != null) {
                            setState(() => _showSearch = true);
                          } else {
                            widget.onOpenMap?.call();
                          }
                        },
                      ),
                  ],
                ),
              ),
            ),
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: AppSpacing.md,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.panelElevated.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: tokens.panelBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: labelText,
                      child: Text(
                        labelText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(
                              color: tokens.text,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    if (payload.showDescription ||
                        _editingDescription ||
                        (payload.description?.trim().isNotEmpty ?? false)) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      _buildDescriptionSection(tokens),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
