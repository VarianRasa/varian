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
import 'guide_media.dart';
import 'guide_comparison.dart';
import 'landing_motion.dart';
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

// Lead with visually distinct examples. Keep the contents drawer in reading order.
const _featured = ['engage-activities', 'embed-map'];
final _galleryOrder = [
  for (final slug in _featured) featureGuides.firstWhere((g) => g.slug == slug),
  ...featureGuides.where((g) => !_featured.contains(g.slug)),
];

class _DocsScreenState extends State<DocsScreen> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  final _scroll = ScrollController();
  void _filter() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  void _clear() {
    _search.clear();
    _filter();
  }

  void _open(FeatureGuide guide) {
    _scaffold.currentState?.closeDrawer();
    _search.clear();
    context.go('/docs/${guide.slug}');
  }

  @override
  Widget build(BuildContext context) {
    final id = CreativeStudioLocalizations.of(context).isIndonesian;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 860;
    final index = featureGuides.indexWhere((g) => g.slug == widget.topic);
    final gallery = widget.topic == null;
    final gutter = compact ? 16.0 : width * .032;
    return Theme(
      data: AppTheme.lightTheme,
      child: Scaffold(
        key: _scaffold,
        backgroundColor: AppTokens.exhibitPaper,
        drawer: Drawer(
          backgroundColor: Colors.white,
          child: SafeArea(child: _contents(id, index)),
        ),
        body: SafeArea(
          child: LandingTrail(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: AppTokens.exhibitInk),
                    child: gallery
                        ? _gallery(id, width, gutter)
                        : SingleChildScrollView(
                            key: ValueKey('doc-$index'),
                            primary: false,
                            padding: EdgeInsets.fromLTRB(
                              width * .046,
                              compact ? 112 : 135,
                              width * .046,
                              70,
                            ),
                            child: index < 0
                                ? Center(
                                    child: Column(
                                      children: [
                                        Text(
                                          id
                                              ? 'Panduan tidak ditemukan.'
                                              : 'Guide not found.',
                                        ),
                                        TextButton(
                                          onPressed: () => context.go('/docs'),
                                          child: Text(
                                            id ? 'Semua panduan' : 'All guides',
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : _article(id, index, compact),
                          ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: width * .044,
                  right: width * .044,
                  child: Material(
                    color: Colors.white,
                    elevation: 8,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(40),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 6 : 14,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => context.go(landingReturnPath),
                            child: Row(
                              children: [
                                const VarianBrandMark(size: 28),
                                if (!compact)
                                  const Text(
                                    '  Varian',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                      color: AppTokens.exhibitInk,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if (!compact) ...[
                            if (gallery)
                              SizedBox(width: 210, child: _field(id)),
                            const SizedBox(width: 18),
                            TextButton(
                              onPressed: () => context.go(landingReturnPath),
                              child: Text(id ? 'Beranda' : 'Home'),
                            ),
                          ],
                          TextButton(
                            style: TextButton.styleFrom(
                              backgroundColor: const Color(0xffeeeeee),
                              foregroundColor: AppTokens.exhibitInk,
                              shape: const StadiumBorder(),
                              minimumSize: const Size(60, 42),
                            ),
                            onPressed: () => context.go('/docs'),
                            child: Text(id ? 'Panduan' : 'Docs'),
                          ),
                          IconButton(
                            key: const ValueKey('docs-contents'),
                            tooltip: id ? 'Daftar isi' : 'Contents',
                            onPressed: () =>
                                _scaffold.currentState?.openDrawer(),
                            icon: const Icon(shadcn.LucideIcons.menu, size: 19),
                          ),
                          const GuideLanguageButton(
                            color: AppTokens.exhibitInk,
                          ),
                          if (compact)
                            IconButton(
                              tooltip: id ? 'Buka kanvas' : 'Open canvas',
                              onPressed: () => openWorkspaceCanvas(context),
                              icon: const Icon(shadcn.LucideIcons.arrowUpRight),
                            )
                          else
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xffe6e6e6),
                                foregroundColor: AppTokens.exhibitInk,
                                shape: const StadiumBorder(),
                                minimumSize: const Size(128, 44),
                              ),
                              onPressed: () => openWorkspaceCanvas(context),
                              iconAlignment: IconAlignment.end,
                              icon: const Icon(
                                shadcn.LucideIcons.arrowUpRight,
                                size: 18,
                              ),
                              label: Text(id ? 'Buka kanvas' : 'Open canvas'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _gallery(bool id, double width, double gutter) {
    final small = width < 720;
    final size =
        (width *
                (small
                    ? .235
                    : id
                    ? .122
                    : .133))
            .clamp(48.0, 190.0);
    final matching = _galleryOrder
        .where((g) => g.matches(_search.text))
        .toList();
    final searching = _search.text.trim().isNotEmpty;
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(
          child: AnimatedSize(
            duration: AppMotion.durationFor(context, AppMotion.standard),
            child: searching
                ? const SizedBox(height: 115)
                : Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      small ? 135 : 157,
                      20,
                      small ? 48 : 76,
                    ),
                    child: Column(
                      children: [
                        Text(
                          id ? 'Semua fitur Varian' : 'All Varian features',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FittedBox(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                bottom: 0,
                                left: size * 1.04,
                                child: Transform.rotate(
                                  angle: -.09,
                                  child: Container(
                                    width: size * 1.28,
                                    height: size * .033,
                                    color: const Color(0xffffd51d),
                                  ),
                                ),
                              ),
                              Text(
                                id ? 'Panduan.' : 'Docs.',
                                style: TextStyle(
                                  fontSize: size,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -size * .065,
                                  height: 1.08,
                                ),
                              ),
                              Positioned(
                                top: -size * .12,
                                right: size * .17,
                                child: Transform.rotate(
                                  angle: .22,
                                  child: Icon(
                                    Icons.emergency,
                                    size: size * .30,
                                    color: const Color(0xff7954ff),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 38),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 565),
                          child: Text(
                            id
                                ? 'Pelajari cara membuat diagram, menata catatan, dan bekerja bersama di kanvas Varian lewat contoh dan video.'
                                : 'Explore the tools in Varian with step-by-step guides and videos for drawing diagrams, organizing notes and working together.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.55,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        if (matching.isEmpty)
          SliverToBoxAdapter(
            child: Center(
              child: Text(
                id
                    ? 'Tidak ada hasil. Coba kata lain.'
                    : 'No results. Try another term.',
              ),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 60),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: small ? 1 : 2,
              crossAxisSpacing: 20,
              mainAxisSpacing: 20,
              childAspectRatio: small ? 1.42 : 16 / 9,
            ),
            itemCount: matching.length,
            itemBuilder: (context, i) {
              final g = matching[i];
              return _Cover(
                key: ValueKey(
                  width < 860 ? 'cover-${g.slug}' : 'topic-${g.slug}',
                ),
                guide: g,
                id: id,
                open: () => _open(g),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _field(bool id) => TextField(
    controller: _search,
    key: const ValueKey('docs-search'),
    onChanged: (_) => _filter(),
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
              onPressed: () => _clear(),
            ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
  Widget _contents(bool id, int index) {
    const tokens = AppTokens.light;
    return Column(
      children: [
        Padding(padding: const EdgeInsets.all(20), child: _field(id)),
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
    final media = guide.recording;
    final name = media.title.localize(id);
    final meta = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => context.go('/docs'),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: Text(id ? 'Semua panduan' : 'All guides'),
        ),
        const SizedBox(height: 24),
        Text(
          id ? 'Kategori' : 'Category',
          style: const TextStyle(
            fontSize: 28,
            letterSpacing: AppTypography.exhibitSubheadingTracking,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _category(guide, id),
          style: const TextStyle(fontSize: 17, color: Colors.black54),
        ),
        const SizedBox(height: 30),
        Text(
          id ? 'Tentang fitur' : 'Overview',
          style: const TextStyle(
            fontSize: 28,
            letterSpacing: AppTypography.exhibitSubheadingTracking,
          ),
        ),
        const SizedBox(height: 8),
        SelectableText(
          guide.summary.localize(id),
          style: const TextStyle(
            fontSize: 17,
            height: 1.5,
            color: Colors.black87,
          ),
        ),
      ],
    );
    Widget video(FeatureGuide item) {
      final label = item.title.localize(id);
      return LandingFeatureVideo(
        key: ValueKey('guide-video-${item.slug}'),
        slug: item.slug,
        title: label,
        description: '',
        playLabel: id ? 'Putar $label' : 'Play $label',
        pauseLabel: id ? 'Jeda $label' : 'Pause $label',
        unavailableLabel: id
            ? 'Rekaman tidak tersedia.'
            : 'Recording unavailable.',
        autoplay: true,
        exhibitTheme: true,
        showCaption: false,
      );
    }

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!guide.hasVideo)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(id ? 'Video terkait · $name' : 'Related video · $name'),
          ),
        if (kIsWeb) video(media),
        if (compact) meta,
      ],
    );
    final heading = TextStyle(
      fontSize: compact ? 29 : 38,
      height: 1.15,
      letterSpacing: AppTypography.exhibitHeadingTracking,
      fontWeight: FontWeight.w500,
    );
    final gap = SizedBox(height: compact ? 52 : 90);
    Widget companion(FeatureGuide item) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (kIsWeb) video(item),
        const SizedBox(height: 16),
        InkWell(
          onTap: () => _open(item),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.title.localize(id),
                    style: const TextStyle(
                      fontSize: 24,
                      letterSpacing: AppTypography.exhibitCompanionTracking,
                    ),
                  ),
                ),
                const Icon(Icons.north_east),
              ],
            ),
          ),
        ),
        Text(
          item.summary.localize(id),
          style: const TextStyle(
            fontSize: 16,
            color: Colors.black87,
            height: 1.5,
          ),
        ),
      ],
    );
    final related = guide.related.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: compact ? 0 : MediaQuery.sizeOf(context).width * .234,
            bottom: compact ? 28 : 60,
          ),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                fontSize: compact ? 38 : 56,
                height: 1.23,
                fontWeight: FontWeight.w400,
                letterSpacing: AppTypography.exhibitDisplayTracking,
              ),
            ),
          ),
        ),
        if (compact)
          body
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 26,
                child: Padding(
                  padding: const EdgeInsets.only(right: 42),
                  child: meta,
                ),
              ),
              Expanded(flex: 74, child: body),
            ],
          ),
        gap,
        Text(id ? 'Cara menggunakan' : 'How to use it', style: heading),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: SelectionArea(
              child: Text(
                guide.instructions.localize(id),
                style: const TextStyle(fontSize: 19, height: 1.6),
              ),
            ),
          ),
        ),
        if (kIsWeb) ...[
          const SizedBox(height: 42),
          if (!guide.hasVideo)
            Text(
              id ? 'Contoh terkait · $name' : 'Related example · $name',
              style: const TextStyle(fontSize: 22),
            ),
          GuideComparison(key: ValueKey(media.slug), media: media, id: id),
        ],
        gap,
        Text(id ? 'Fitur terkait' : 'Related features', style: heading),
        const SizedBox(height: 30),
        if (compact) ...[
          companion(related.first),
          const SizedBox(height: 40),
          companion(related.last),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: companion(related.first)),
              const SizedBox(width: 24),
              Expanded(child: companion(related.last)),
            ],
          ),
        gap,
        Center(
          child: TextButton.icon(
            onPressed: () => context.go('/docs'),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.north_east, size: 32),
            label: Text(
              id ? 'Jelajahi semua fitur' : 'Explore all features',
              style: heading,
            ),
          ),
        ),
        const Divider(),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            if (index > 0)
              TextButton.icon(
                onPressed: () => _open(featureGuides[index - 1]),
                icon: const Icon(Icons.arrow_back),
                label: Text(featureGuides[index - 1].title.localize(id)),
              ),
            if (index + 1 < featureGuides.length)
              TextButton.icon(
                onPressed: () => _open(featureGuides[index + 1]),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward),
                label: Text(featureGuides[index + 1].title.localize(id)),
              ),
          ],
        ),
      ],
    );
  }
}

String _category(FeatureGuide guide, bool id) => guideSections.entries
    .firstWhere((e) => e.value.contains(guide))
    .key
    .localize(id);

Widget _photo(FeatureGuide media) => Image.network(
  'feature-videos/landing-${media.slug}.webp',
  fit: BoxFit.cover,
  errorBuilder: (_, _, _) =>
      const Center(child: Icon(Icons.image_not_supported_outlined)),
);

class _Cover extends StatefulWidget {
  const _Cover({
    super.key,
    required this.guide,
    required this.id,
    required this.open,
  });
  final FeatureGuide guide;
  final bool id;
  final VoidCallback open;
  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> {
  bool hover = false, focus = false;
  @override
  Widget build(BuildContext context) {
    final active = hover || focus;
    final g = widget.guide;
    final id = widget.id;
    final motion = AppMotion.durationFor(context, AppMotion.standard);
    final reduce = MediaQuery.disableAnimationsOf(context);
    const colors = [0xff2542b8, 0xffa44521, 0xff583eb3, 0xff116858, 0xffa93355];
    final tint = Color(colors[featureGuides.indexOf(g) % colors.length]);
    return Material(
      color: tint,
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: widget.open,
        onHover: (v) => setState(() => hover = v),
        onFocusChange: (v) => setState(() => focus = v),
        child: LayoutBuilder(
          builder: (context, box) {
            final font = (box.maxWidth * .057).clamp(25.0, 44.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (kIsWeb)
                  AnimatedScale(
                    duration: motion,
                    curve: Curves.easeOutCubic,
                    scale: active && !reduce ? 1.18 : 1.06,
                    child: _photo(g.recording),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0xb0000000),
                        tint.withValues(alpha: .16),
                        Colors.black87,
                      ],
                      stops: const [0, .31, 1],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(box.maxWidth < 450 ? 15 : 23),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(
                        alignment: Alignment.topRight,
                        child: Text(
                          _category(g, id).toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            letterSpacing: AppTypography.exhibitEyebrowTracking,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: box.maxWidth * .62,
                        child: Text(
                          g.title.localize(id),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: font,
                            height: 1,
                            letterSpacing: -font * .05,
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 13),
                      Row(
                        children: [
                          Text(
                            id ? 'BUKA PANDUAN' : 'EXPLORE GUIDE',
                            style: const TextStyle(
                              fontSize: 11,
                              letterSpacing:
                                  AppTypography.exhibitEyebrowTracking,
                              color: Colors.white,
                            ),
                          ),
                          const Spacer(),
                          AnimatedSlide(
                            offset: active && !reduce
                                ? const Offset(0, -.2)
                                : Offset.zero,
                            duration: motion,
                            child: Icon(
                              Icons.north_east,
                              color: active
                                  ? const Color(0xffffdc31)
                                  : Colors.white,
                              size: 25,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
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
