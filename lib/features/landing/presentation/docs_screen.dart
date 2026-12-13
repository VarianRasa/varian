import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/web_host.dart';
import 'package:varian/app/web_host_launcher.dart';
import 'package:varian/app/widgets/varian_logo.dart';
import 'package:varian/features/governance/state/accessibility_settings_provider.dart';

import 'feature_guides.dart';
import 'landing_feature_video.dart';

class GuideLanguageButton extends ConsumerWidget {
  const GuideLanguageButton({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = CreativeStudioLocalizations.of(context).isIndonesian;
    return Tooltip(
      message: id ? 'Switch to English' : 'Ganti ke Bahasa Indonesia',
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: color ?? context.appTokens.text,
          minimumSize: const Size(44, 44),
        ),
        onPressed: () {
          final current = ref.read(accessibilitySettingsProvider);
          ref
              .read(accessibilitySettingsProvider.notifier)
              .update(current.copyWith(locale: id ? 'en' : 'id'));
        },
        child: Text(id ? 'EN' : 'ID'),
      ),
    );
  }
}

class DocsScreen extends StatefulWidget {
  const DocsScreen({super.key, this.topic});
  final String? topic;

  @override
  State<DocsScreen> createState() => _DocsScreenState();
}

class _DocsScreenState extends State<DocsScreen> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(FeatureGuide guide) {
    _scaffold.currentState?.closeDrawer();
    context.go('/docs/${guide.slug}');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final id = CreativeStudioLocalizations.of(context).isIndonesian;
    final compact = MediaQuery.sizeOf(context).width < 860;
    final index = widget.topic == null
        ? 0
        : featureGuides.indexWhere((item) => item.slug == widget.topic);
    final rail = _contents(id, index);
    return Scaffold(
      key: _scaffold,
      backgroundColor: tokens.canvas,
      drawer: compact
          ? Drawer(
              backgroundColor: tokens.panel,
              child: SafeArea(child: rail),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? AppSpacing.sm : 32,
              ),
              height: 72,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: tokens.panelBorder)),
              ),
              child: Row(
                children: [
                  if (compact)
                    IconButton(
                      key: const ValueKey('docs-contents'),
                      onPressed: () => _scaffold.currentState?.openDrawer(),
                      tooltip: id ? 'Daftar isi' : 'Contents',
                      icon: const Icon(shadcn.LucideIcons.menu),
                    ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: compact
                          ? MediaQuery.sizeOf(context).width - 174
                          : 200,
                    ),
                    child: TextButton.icon(
                      onPressed: () => context.go(landingReturnPath),
                      icon: const VarianBrandMark(size: 28),
                      label: Text(
                        'Varian',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.text,
                          fontWeight: FontWeight.w800,
                          fontSize: 21,
                          letterSpacing: -.75,
                        ),
                      ),
                    ),
                  ),
                  if (!compact)
                    Text(
                      id ? '  /  Dokumentasi' : '  /  Docs',
                      style: TextStyle(color: tokens.textMuted),
                    ),
                  const SizedBox(width: AppSpacing.xs),
                  const Spacer(),
                  const GuideLanguageButton(),
                  if (compact)
                    IconButton(
                      tooltip: id ? 'Buka kanvas' : 'Open canvas',
                      onPressed: () => openWorkspaceCanvas(context),
                      icon: const Icon(shadcn.LucideIcons.arrowUpRight),
                    )
                  else
                    FilledButton.icon(
                      onPressed: () => openWorkspaceCanvas(context),
                      icon: const Icon(
                        shadcn.LucideIcons.arrowUpRight,
                        size: 18,
                      ),
                      label: Text(id ? 'Buka kanvas' : 'Open canvas'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!compact) ...[
                    SizedBox(width: 306, child: rail),
                    VerticalDivider(width: 1, color: tokens.panelBorder),
                  ],
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey('doc-$index'),
                      primary: false,
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 22 : 48,
                        vertical: compact ? 32 : 56,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 700),
                          child: index < 0
                              ? Column(
                                  children: [
                                    Text(
                                      id
                                          ? 'Panduan tidak ditemukan.'
                                          : 'Guide not found.',
                                    ),
                                    TextButton(
                                      onPressed: () => context.go('/docs'),
                                      child: Text(
                                        id
                                            ? 'Buka panduan pertama'
                                            : 'Open the first guide',
                                      ),
                                    ),
                                  ],
                                )
                              : _article(id, index, compact),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contents(bool id, int index) {
    final tokens = context.appTokens;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: TextField(
            controller: _search,
            key: const ValueKey('docs-search'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (value) {
              final match = featureGuides
                  .where((item) => item.matches(value))
                  .firstOrNull;
              if (match != null) _open(match);
            },
            decoration: InputDecoration(
              hintText: id ? 'Cari panduan' : 'Search guides',
              prefixIcon: const Icon(shadcn.LucideIcons.search, size: 18),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: id ? 'Hapus pencarian' : 'Clear search',
                      icon: const Icon(shadcn.LucideIcons.x, size: 18),
                      onPressed: () => setState(_search.clear),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(tokens.controlRadius),
              ),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            primary: false,
            key: ValueKey(_search.text),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!featureGuides.any((guide) => guide.matches(_search.text)))
                  Text(
                    id
                        ? 'Tidak ada hasil. Coba kata lain.'
                        : 'No results. Try another term.',
                  ),
                for (final section in guideSections.entries)
                  if (section.value.any(
                    (guide) => guide.matches(_search.text),
                  )) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
                      child: Text(
                        section.key.localize(id),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: tokens.text,
                        ),
                      ),
                    ),
                    for (final guide in section.value.where(
                      (item) => item.matches(_search.text),
                    ))
                      _TopicLink(
                        key: ValueKey(guide.slug),
                        current: index >= 0 && featureGuides[index] == guide,
                        child: ListTile(
                          key: ValueKey('topic-${guide.slug}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          minTileHeight: 44,
                          selected: index >= 0 && featureGuides[index] == guide,
                          selectedColor: tokens.text,
                          selectedTileColor: tokens.accentSoft,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                          ),
                          onTap: () => _open(guide),
                          title: Text(
                            guide.title.localize(id),
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      ),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _article(bool id, int index, bool compact) {
    final guide = featureGuides[index];
    final title = guide.title.localize(id);
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectionArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w800,
                    fontSize: compact ? 34 : 48,
                    height: 1.1,
                    letterSpacing: -1.25,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                guide.summary.localize(id),
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 19,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                id ? 'Cara menggunakan' : 'How to use it',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                guide.instructions.localize(id),
                style: TextStyle(
                  color: tokens.text,
                  fontSize: 17,
                  height: 1.65,
                ),
              ),
            ],
          ),
        ),
        if (kIsWeb && guide.hasVideo) ...[
          const SizedBox(height: 30),
          LandingFeatureVideo(
            slug: guide.slug,
            title: title,
            description: id ? 'Contoh di Varian' : 'Example in Varian',
            playLabel: id ? 'Putar $title' : 'Play $title',
            pauseLabel: id ? 'Jeda $title' : 'Pause $title',
            unavailableLabel: id
                ? 'Rekaman tidak tersedia.'
                : 'Recording unavailable.',
            autoplay: false,
          ),
        ],
        const SizedBox(height: 36),
        Divider(color: tokens.panelBorder),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            if (index > 0)
              TextButton.icon(
                onPressed: () => _open(featureGuides[index - 1]),
                icon: const Icon(shadcn.LucideIcons.arrowLeft, size: 18),
                label: Text(featureGuides[index - 1].title.localize(id)),
              ),
            if (index + 1 < featureGuides.length)
              TextButton.icon(
                onPressed: () => _open(featureGuides[index + 1]),
                iconAlignment: IconAlignment.end,
                icon: const Icon(shadcn.LucideIcons.arrowRight, size: 18),
                label: Text(featureGuides[index + 1].title.localize(id)),
              ),
          ],
        ),
      ],
    );
  }
}

/// The guide index is small enough to lay out as one column. Reveal the
/// selected row after layout even for deep links or a freshly opened drawer.
class _TopicLink extends StatefulWidget {
  const _TopicLink({super.key, required this.current, required this.child});
  final bool current;
  final Widget child;

  @override
  State<_TopicLink> createState() => _TopicLinkState();
}

class _TopicLinkState extends State<_TopicLink> {
  @override
  void initState() {
    super.initState();
    if (widget.current) _reveal();
  }

  @override
  void didUpdateWidget(_TopicLink oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current && !oldWidget.current) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.current) {
        Scrollable.ensureVisible(context, alignment: .4);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
