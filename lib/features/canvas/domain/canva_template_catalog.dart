import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'deck_template_composer.dart';

/// Real design categories mirroring https://www.canva.com/templates.
enum CanvaTemplateCategory {
  all('All'),
  presentations('Presentations'),
  socialMedia('Social Media'),
  posters('Posters'),
  flyers('Flyers'),
  resumes('Resumes'),
  businessCards('Business Cards'),
  logos('Logos'),
  invitations('Invitations'),
  menusPrint('Menus & Print'),
  infographics('Infographics'),
  videosDocs('Videos & Docs');

  final String label;
  const CanvaTemplateCategory(this.label);
}

/// Visual layout archetypes used by both the live miniature preview card and
/// the real editable canvas node composer.
enum CanvaLayoutKind {
  heroCover,
  splitEditorial,
  kpiShowcase,
  socialPromo,
  tallStory,
  boldPoster,
  minimalResume,
  businessCard,
  logoMark,
  elegantInvite,
  menuList,
  processSteps,
  certificate,
  videoTitle,
  comparison,
}

@immutable
class CanvaTemplatePalette {
  final String id;
  final String label;
  final Color background;
  final Color surface;
  final Color accent;
  final Color ink;
  final Color muted;

  const CanvaTemplatePalette({
    required this.id,
    required this.label,
    required this.background,
    required this.surface,
    required this.accent,
    required this.ink,
    required this.muted,
  });

  static const midnight = CanvaTemplatePalette(
    id: 'midnight',
    label: 'Midnight',
    background: Color(0xFF0F172A),
    surface: Color(0xFF1E293B),
    accent: Color(0xFF38BDF8),
    ink: Color(0xFFF8FAFC),
    muted: Color(0xFF94A3B8),
  );

  static const paper = CanvaTemplatePalette(
    id: 'paper',
    label: 'Clean Paper',
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFF1F5F9),
    accent: Color(0xFF1D4ED8),
    ink: Color(0xFF0F172A),
    muted: Color(0xFF475569),
  );

  static const creamEditorial = CanvaTemplatePalette(
    id: 'cream',
    label: 'Warm Linen',
    background: Color(0xFFF7F2EA),
    surface: Color(0xFFEDE4D5),
    accent: Color(0xFFB45309),
    ink: Color(0xFF292018),
    muted: Color(0xFF6B5B4B),
  );

  static const forest = CanvaTemplatePalette(
    id: 'forest',
    label: 'Sage Forest',
    background: Color(0xFF0B2F26),
    surface: Color(0xFF134438),
    accent: Color(0xFF34D399),
    ink: Color(0xFFECFDF5),
    muted: Color(0xFFA7F3D0),
  );

  static const terracotta = CanvaTemplatePalette(
    id: 'terracotta',
    label: 'Terracotta',
    background: Color(0xFFFBF3EE),
    surface: Color(0xFFF2E1D7),
    accent: Color(0xFFC2410C),
    ink: Color(0xFF2E160F),
    muted: Color(0xFF7A4E3E),
  );

  static const blush = CanvaTemplatePalette(
    id: 'blush',
    label: 'Blush Rose',
    background: Color(0xFFFDF2F6),
    surface: Color(0xFFF8E1EA),
    accent: Color(0xFFBE185D),
    ink: Color(0xFF381224),
    muted: Color(0xFF7E4A60),
  );

  static const cobalt = CanvaTemplatePalette(
    id: 'cobalt',
    label: 'Cobalt Studio',
    background: Color(0xFF0A2463),
    surface: Color(0xFF163682),
    accent: Color(0xFFFBBF24),
    ink: Color(0xFFFFFFFF),
    muted: Color(0xFFBFDBFE),
  );

  static const charcoal = CanvaTemplatePalette(
    id: 'charcoal',
    label: 'Charcoal Gold',
    background: Color(0xFF18181B),
    surface: Color(0xFF27272A),
    accent: Color(0xFFEAB308),
    ink: Color(0xFFFAFAFA),
    muted: Color(0xFFA1A1AA),
  );

  static const List<CanvaTemplatePalette> all = [
    paper,
    midnight,
    creamEditorial,
    forest,
    terracotta,
    blush,
    cobalt,
    charcoal,
  ];
}

@immutable
class CanvaTemplateSpec {
  final String id;
  final String title;
  final CanvaTemplateCategory category;
  final CanvaLayoutKind layout;
  final String formatLabel;
  final int widthPx;
  final int heightPx;
  final CanvaTemplatePalette palette;
  final String fontFamily;
  final String headline;
  final String subtitle;
  final String tag;
  final List<String> items;
  final List<String> keywords;

  const CanvaTemplateSpec({
    required this.id,
    required this.title,
    required this.category,
    required this.layout,
    required this.formatLabel,
    required this.widthPx,
    required this.heightPx,
    required this.palette,
    this.fontFamily = 'Inter',
    required this.headline,
    this.subtitle = '',
    this.tag = '',
    this.items = const [],
    this.keywords = const [],
  });

  double get aspectRatio => widthPx / heightPx;

  String get dimensionsText => '$widthPx x $heightPx px';
}

/// Multi-slide deck pack composed of sequential [CanvaTemplateSpec] slides.
@immutable
class CanvaDeckPackSpec {
  final String id;
  final String title;
  final String subtitle;
  final CanvaTemplateCategory category;
  final CanvaTemplatePalette palette;
  final List<CanvaTemplateSpec> slides;
  final List<String> keywords;

  const CanvaDeckPackSpec({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.palette,
    required this.slides,
    this.keywords = const [],
  });

  double get aspectRatio => slides.isEmpty ? 16 / 9 : slides.first.aspectRatio;

  String get dimensionsText =>
      slides.isEmpty ? '1920 x 1080 px' : slides.first.dimensionsText;
}

/// Comprehensive original template catalog covering Canva's real template
/// categories, exact platform aspect ratios, and editable multi-node layouts.
abstract final class CanvaTemplateCatalog {
  static const List<CanvaTemplateSpec> all = [
    // Presentations (16:9)
    CanvaTemplateSpec(
      id: 'pres-pitch-deck',
      title: 'Startup Pitch Deck',
      category: CanvaTemplateCategory.presentations,
      layout: CanvaLayoutKind.heroCover,
      formatLabel: 'Presentation 16:9',
      widthPx: 1920,
      heightPx: 1080,
      palette: CanvaTemplatePalette.midnight,
      fontFamily: 'Inter',
      tag: 'PITCH 2026',
      headline: 'Series A Product Vision',
      subtitle: 'Problem, traction, business model, and growth roadmap',
      keywords: ['deck', 'slides', 'pitch', 'startup', 'business'],
    ),
    CanvaTemplateSpec(
      id: 'pres-editorial',
      title: 'Editorial Case Study',
      category: CanvaTemplateCategory.presentations,
      layout: CanvaLayoutKind.splitEditorial,
      formatLabel: 'Presentation 16:9',
      widthPx: 1920,
      heightPx: 1080,
      palette: CanvaTemplatePalette.creamEditorial,
      fontFamily: 'Playfair Display',
      tag: 'CASE STUDY',
      headline: 'Redesigning Everyday Workflows',
      subtitle: 'Research insights, layout exploration, and shipped results',
      items: ['Discovery', 'Prototype', 'Launch'],
      keywords: ['portfolio', 'slides', 'case study', 'serif'],
    ),
    CanvaTemplateSpec(
      id: 'pres-kpi',
      title: 'Quarterly KPI Review',
      category: CanvaTemplateCategory.presentations,
      layout: CanvaLayoutKind.kpiShowcase,
      formatLabel: 'Presentation 16:9',
      widthPx: 1920,
      heightPx: 1080,
      palette: CanvaTemplatePalette.cobalt,
      fontFamily: 'Poppins',
      tag: 'Q4 REPORT',
      headline: 'Performance Snapshot',
      items: ['Metric A', 'Metric B', 'Metric C'],
      keywords: ['metrics', 'report', 'kpi', 'analytics', 'business'],
    ),
    CanvaTemplateSpec(
      id: 'pres-workshop',
      title: 'Creative Workshop Deck',
      category: CanvaTemplateCategory.presentations,
      layout: CanvaLayoutKind.processSteps,
      formatLabel: 'Presentation 16:9',
      widthPx: 1920,
      heightPx: 1080,
      palette: CanvaTemplatePalette.forest,
      fontFamily: 'Poppins',
      tag: 'WORKSHOP',
      headline: 'Design Sprint Agenda',
      items: ['01 Align', '02 Sketch', '03 Test'],
      keywords: ['agenda', 'sprint', 'team', 'education'],
    ),

    // Social Media
    CanvaTemplateSpec(
      id: 'social-ig-square',
      title: 'Instagram Announcement',
      category: CanvaTemplateCategory.socialMedia,
      layout: CanvaLayoutKind.socialPromo,
      formatLabel: 'Instagram Post 1:1',
      widthPx: 1080,
      heightPx: 1080,
      palette: CanvaTemplatePalette.terracotta,
      fontFamily: 'Playfair Display',
      tag: 'NEW DROP',
      headline: 'Autumn Studio Release',
      subtitle: 'Explore the collection online today',
      keywords: ['instagram', 'post', 'square', 'promo', 'social'],
    ),
    CanvaTemplateSpec(
      id: 'social-ig-story',
      title: 'Instagram Story Highlight',
      category: CanvaTemplateCategory.socialMedia,
      layout: CanvaLayoutKind.tallStory,
      formatLabel: 'Story / Reels 9:16',
      widthPx: 1080,
      heightPx: 1920,
      palette: CanvaTemplatePalette.blush,
      fontFamily: 'Playfair Display',
      tag: 'DAILY UPDATE',
      headline: 'Behind the Scenes',
      subtitle: 'Tap to see today on set',
      keywords: ['story', 'instagram', 'reels', 'tiktok', 'vertical'],
    ),
    CanvaTemplateSpec(
      id: 'social-carousel',
      title: 'LinkedIn Carousel Cover',
      category: CanvaTemplateCategory.socialMedia,
      layout: CanvaLayoutKind.heroCover,
      formatLabel: 'Portrait Post 4:5',
      widthPx: 1080,
      heightPx: 1350,
      palette: CanvaTemplatePalette.paper,
      fontFamily: 'Inter',
      tag: 'SWIPE GUIDE',
      headline: '5 Habits of Focused Teams',
      subtitle: 'Practical playbooks for remote product squads',
      keywords: ['linkedin', 'carousel', 'guide', 'tips'],
    ),
    CanvaTemplateSpec(
      id: 'social-yt-thumb',
      title: 'YouTube Thumbnail',
      category: CanvaTemplateCategory.socialMedia,
      layout: CanvaLayoutKind.videoTitle,
      formatLabel: 'Thumbnail 16:9',
      widthPx: 1280,
      heightPx: 720,
      palette: CanvaTemplatePalette.charcoal,
      fontFamily: 'Poppins',
      tag: 'TUTORIAL',
      headline: 'BUILD FASTER',
      subtitle: 'Complete Walkthrough',
      keywords: ['youtube', 'thumbnail', 'video', 'cover'],
    ),
    CanvaTemplateSpec(
      id: 'social-x-banner',
      title: 'Profile Banner Header',
      category: CanvaTemplateCategory.socialMedia,
      layout: CanvaLayoutKind.splitEditorial,
      formatLabel: 'Header 3:1',
      widthPx: 1500,
      heightPx: 500,
      palette: CanvaTemplatePalette.midnight,
      fontFamily: 'Inter',
      tag: 'STUDIO',
      headline: 'Design. Ship. Repeat.',
      subtitle: 'Open product notes & experiments',
      keywords: ['twitter', 'x', 'header', 'banner', 'linkedin'],
    ),

    // Posters
    CanvaTemplateSpec(
      id: 'poster-exhibition',
      title: 'Exhibition Poster',
      category: CanvaTemplateCategory.posters,
      layout: CanvaLayoutKind.boldPoster,
      formatLabel: 'Poster A4',
      widthPx: 1240,
      heightPx: 1754,
      palette: CanvaTemplatePalette.creamEditorial,
      fontFamily: 'Playfair Display',
      tag: 'OCT 12 TO 24',
      headline: 'Form & Material',
      subtitle: 'Contemporary print exhibition at Main Hall',
      keywords: ['poster', 'art', 'gallery', 'event', 'print'],
    ),
    CanvaTemplateSpec(
      id: 'poster-concert',
      title: 'Night Session Poster',
      category: CanvaTemplateCategory.posters,
      layout: CanvaLayoutKind.boldPoster,
      formatLabel: 'Poster A4',
      widthPx: 1240,
      heightPx: 1754,
      palette: CanvaTemplatePalette.cobalt,
      fontFamily: 'Poppins',
      tag: 'LIVE SESSION',
      headline: 'MIDNIGHT ACOUSTIC',
      subtitle: 'Friday 20:00 at Studio Terrace',
      keywords: ['music', 'concert', 'event', 'night', 'poster'],
    ),
    CanvaTemplateSpec(
      id: 'poster-promo',
      title: 'Seasonal Sale Poster',
      category: CanvaTemplateCategory.posters,
      layout: CanvaLayoutKind.socialPromo,
      formatLabel: 'Poster A4',
      widthPx: 1240,
      heightPx: 1754,
      palette: CanvaTemplatePalette.terracotta,
      fontFamily: 'Poppins',
      tag: 'WEEKEND OFFER',
      headline: 'Archive Market',
      subtitle: 'Selected prints & stationery on display',
      keywords: ['sale', 'promo', 'market', 'shop', 'poster'],
    ),

    // Flyers
    CanvaTemplateSpec(
      id: 'flyer-workshop',
      title: 'Community Workshop Flyer',
      category: CanvaTemplateCategory.flyers,
      layout: CanvaLayoutKind.processSteps,
      formatLabel: 'Flyer A5',
      widthPx: 1050,
      heightPx: 1485,
      palette: CanvaTemplatePalette.paper,
      fontFamily: 'Inter',
      tag: 'OPEN SEAT',
      headline: 'Weekend Design Lab',
      items: ['Intro & Sketch', 'Live Critique', 'Showcase'],
      keywords: ['flyer', 'workshop', 'class', 'event'],
    ),
    CanvaTemplateSpec(
      id: 'flyer-grand-open',
      title: 'Grand Opening Flyer',
      category: CanvaTemplateCategory.flyers,
      layout: CanvaLayoutKind.boldPoster,
      formatLabel: 'Flyer A5',
      widthPx: 1050,
      heightPx: 1485,
      palette: CanvaTemplatePalette.forest,
      fontFamily: 'Playfair Display',
      tag: 'NOW OPEN',
      headline: 'Roast & Paper Cafe',
      subtitle: 'Visit our new corner space every morning',
      keywords: ['opening', 'cafe', 'flyer', 'business'],
    ),

    // Resumes
    CanvaTemplateSpec(
      id: 'resume-modern',
      title: 'Modern Product CV',
      category: CanvaTemplateCategory.resumes,
      layout: CanvaLayoutKind.minimalResume,
      formatLabel: 'Resume A4',
      widthPx: 1240,
      heightPx: 1754,
      palette: CanvaTemplatePalette.paper,
      fontFamily: 'Inter',
      tag: 'PRODUCT DESIGNER',
      headline: 'Your Name',
      subtitle: 'email@domain.com · Portfolio URL · City',
      items: ['Experience', 'Education', 'Skills'],
      keywords: ['cv', 'resume', 'job', 'career', 'a4'],
    ),
    CanvaTemplateSpec(
      id: 'resume-editorial',
      title: 'Editorial Serif Resume',
      category: CanvaTemplateCategory.resumes,
      layout: CanvaLayoutKind.minimalResume,
      formatLabel: 'Resume A4',
      widthPx: 1240,
      heightPx: 1754,
      palette: CanvaTemplatePalette.creamEditorial,
      fontFamily: 'Playfair Display',
      tag: 'CREATIVE DIRECTOR',
      headline: 'Your Name',
      subtitle: 'Available for freelance & full-time roles',
      items: ['Profile', 'Selected Work', 'Contact'],
      keywords: ['resume', 'cv', 'editorial', 'designer'],
    ),

    // Business Cards
    CanvaTemplateSpec(
      id: 'card-minimal',
      title: 'Minimal Studio Card',
      category: CanvaTemplateCategory.businessCards,
      layout: CanvaLayoutKind.businessCard,
      formatLabel: 'Card 3.5 x 2 in',
      widthPx: 1050,
      heightPx: 600,
      palette: CanvaTemplatePalette.paper,
      fontFamily: 'Inter',
      tag: 'DESIGN STUDIO',
      headline: 'Your Name',
      subtitle: 'hello@studio.example · +00 000 0000',
      keywords: ['business card', 'contact', 'print', 'namecard'],
    ),
    CanvaTemplateSpec(
      id: 'card-executive',
      title: 'Dark Gold Business Card',
      category: CanvaTemplateCategory.businessCards,
      layout: CanvaLayoutKind.businessCard,
      formatLabel: 'Card 3.5 x 2 in',
      widthPx: 1050,
      heightPx: 600,
      palette: CanvaTemplatePalette.charcoal,
      fontFamily: 'Playfair Display',
      tag: 'FOUNDER',
      headline: 'Your Name',
      subtitle: 'studio.example · Jakarta',
      keywords: ['business card', 'luxury', 'gold', 'dark'],
    ),

    // Logos
    CanvaTemplateSpec(
      id: 'logo-monogram',
      title: 'Clean Monogram Logo',
      category: CanvaTemplateCategory.logos,
      layout: CanvaLayoutKind.logoMark,
      formatLabel: 'Logo 1:1',
      widthPx: 1000,
      heightPx: 1000,
      palette: CanvaTemplatePalette.paper,
      fontFamily: 'Inter',
      tag: 'ESTABLISHED',
      headline: 'VA',
      subtitle: 'YOUR BRAND',
      keywords: ['logo', 'brand', 'monogram', 'mark', 'identity'],
    ),
    CanvaTemplateSpec(
      id: 'logo-serif',
      title: 'Boutique Seal Logo',
      category: CanvaTemplateCategory.logos,
      layout: CanvaLayoutKind.logoMark,
      formatLabel: 'Logo 1:1',
      widthPx: 1000,
      heightPx: 1000,
      palette: CanvaTemplatePalette.creamEditorial,
      fontFamily: 'Playfair Display',
      tag: 'ATELIER',
      headline: 'M&C',
      subtitle: 'HANDCRAFTED GOODS',
      keywords: ['logo', 'seal', 'boutique', 'serif'],
    ),

    // Invitations
    CanvaTemplateSpec(
      id: 'invite-wedding',
      title: 'Wedding Save the Date',
      category: CanvaTemplateCategory.invitations,
      layout: CanvaLayoutKind.elegantInvite,
      formatLabel: 'Invite 5 x 7 in',
      widthPx: 1050,
      heightPx: 1470,
      palette: CanvaTemplatePalette.blush,
      fontFamily: 'Playfair Display',
      tag: 'SAVE THE DATE',
      headline: 'A & B',
      subtitle: 'Saturday · October 18 · Garden Pavilion',
      keywords: ['wedding', 'invite', 'invitation', 'card'],
    ),
    CanvaTemplateSpec(
      id: 'invite-party',
      title: 'Birthday Celebration',
      category: CanvaTemplateCategory.invitations,
      layout: CanvaLayoutKind.elegantInvite,
      formatLabel: 'Invite 5 x 7 in',
      widthPx: 1050,
      heightPx: 1470,
      palette: CanvaTemplatePalette.terracotta,
      fontFamily: 'Caveat',
      tag: 'YOU ARE INVITED',
      headline: 'Dinner & Music',
      subtitle: 'Please RSVP by Friday evening',
      keywords: ['birthday', 'party', 'invite', 'celebration'],
    ),

    // Menus & Print
    CanvaTemplateSpec(
      id: 'print-cafe-menu',
      title: 'Minimal Cafe Menu',
      category: CanvaTemplateCategory.menusPrint,
      layout: CanvaLayoutKind.menuList,
      formatLabel: 'Menu A4',
      widthPx: 1240,
      heightPx: 1754,
      palette: CanvaTemplatePalette.creamEditorial,
      fontFamily: 'Playfair Display',
      tag: 'HOUSE MENU',
      headline: 'Coffee & Bakery',
      items: ['Espresso Bar', 'Pour Over', 'Fresh Pastry', 'Cold Brew'],
      keywords: ['menu', 'cafe', 'restaurant', 'print', 'a4'],
    ),
    CanvaTemplateSpec(
      id: 'print-certificate',
      title: 'Completion Certificate',
      category: CanvaTemplateCategory.menusPrint,
      layout: CanvaLayoutKind.certificate,
      formatLabel: 'Certificate A4',
      widthPx: 1754,
      heightPx: 1240,
      palette: CanvaTemplatePalette.paper,
      fontFamily: 'Playfair Display',
      tag: 'CERTIFICATE OF COMPLETION',
      headline: 'Recipient Name',
      subtitle: 'Awarded for completing the design program',
      keywords: ['certificate', 'award', 'print', 'diploma'],
    ),

    // Infographics
    CanvaTemplateSpec(
      id: 'info-process',
      title: 'Step-by-Step Infographic',
      category: CanvaTemplateCategory.infographics,
      layout: CanvaLayoutKind.processSteps,
      formatLabel: 'Infographic Tall',
      widthPx: 800,
      heightPx: 1600,
      palette: CanvaTemplatePalette.paper,
      fontFamily: 'Inter',
      tag: 'WORKFLOW',
      headline: 'How We Ship Ideas',
      items: ['01 Discover', '02 Build', '03 Measure'],
      keywords: ['infographic', 'steps', 'process', 'chart'],
    ),
    CanvaTemplateSpec(
      id: 'info-comparison',
      title: 'Two-Option Comparison',
      category: CanvaTemplateCategory.infographics,
      layout: CanvaLayoutKind.comparison,
      formatLabel: 'Comparison 16:9',
      widthPx: 1600,
      heightPx: 900,
      palette: CanvaTemplatePalette.midnight,
      fontFamily: 'Inter',
      tag: 'VS GUIDE',
      headline: 'Option A vs Option B',
      items: ['Option A', 'Option B'],
      keywords: ['comparison', 'vs', 'infographic', 'slide'],
    ),

    // Videos & Docs
    CanvaTemplateSpec(
      id: 'video-intro',
      title: 'Video Intro Slate',
      category: CanvaTemplateCategory.videosDocs,
      layout: CanvaLayoutKind.videoTitle,
      formatLabel: 'Video 16:9',
      widthPx: 1920,
      heightPx: 1080,
      palette: CanvaTemplatePalette.charcoal,
      fontFamily: 'Poppins',
      tag: 'EPISODE 01',
      headline: 'Welcome to the Channel',
      subtitle: 'Design, tools, and creative builds',
      keywords: ['video', 'intro', 'outro', 'youtube', '16:9'],
    ),
    CanvaTemplateSpec(
      id: 'doc-report-cover',
      title: 'Annual Report Cover',
      category: CanvaTemplateCategory.videosDocs,
      layout: CanvaLayoutKind.heroCover,
      formatLabel: 'Document A4',
      widthPx: 1240,
      heightPx: 1754,
      palette: CanvaTemplatePalette.forest,
      fontFamily: 'Playfair Display',
      tag: 'ANNUAL REPORT',
      headline: 'Impact & Outlook 2026',
      subtitle: 'Summary of milestones and next chapter',
      keywords: ['doc', 'document', 'report', 'ebook', 'cover'],
    ),
  ];

  static List<CanvaTemplateSpec> filter({
    required CanvaTemplateCategory category,
    String query = '',
  }) {
    final q = query.trim().toLowerCase();
    return all.where((t) {
      if (category != CanvaTemplateCategory.all && t.category != category) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.category.label.toLowerCase().contains(q) ||
          t.formatLabel.toLowerCase().contains(q) ||
          t.headline.toLowerCase().contains(q) ||
          t.keywords.any((k) => k.toLowerCase().contains(q));
    }).toList();
  }

  /// Composes a fully editable multi-node artboard on the canvas for [spec].
  static List<CanvasNode> compose({
    required CanvaTemplateSpec spec,
    CanvaTemplatePalette? paletteOverride,
    required List<CanvasNode> existingFrames,
    required Offset fallbackCenterWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final palette = paletteOverride ?? spec.palette;
    final scale = math.min(0.55, 680.0 / math.max(spec.widthPx, spec.heightPx));
    final frameW = (spec.widthPx * scale).clamp(260.0, 960.0);
    final frameH = (spec.heightPx * scale).clamp(180.0, 960.0);
    final origin = DeckTemplateComposer.computeNextSlideOrigin(
      existingFrames,
      fallbackCenterWorld: fallbackCenterWorld,
      frameWidth: frameW,
      frameHeight: frameH,
    );

    final frameId = nextId();
    final frame = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: origin.dx,
      y: origin.dy,
      width: frameW,
      height: frameH,
      pageId: pageId,
      name: spec.title,
      payload: FramePayload(
        name: spec.title,
        background: palette.background,
        borderColor: palette.accent.withValues(alpha: 0.35),
        borderWidth: 1.0,
        cornerRadius: 8.0,
        isLandscape: frameW >= frameH,
      ),
    );

    final padX = math.max(20.0, frameW * 0.08);
    final padY = math.max(18.0, frameH * 0.08);
    final contentW = math.max(120.0, frameW - padX * 2);
    final baseUnit = math.min(frameW, frameH);
    final hFont = (baseUnit * 0.095).clamp(18.0, 46.0);
    final subFont = (baseUnit * 0.042).clamp(11.0, 20.0);
    final children = <CanvasNode>[];

    void addText({
      required String text,
      required double x,
      required double y,
      required double w,
      required double h,
      required double fontSize,
      required Color color,
      FontWeight weight = FontWeight.w400,
      TextAlign align = TextAlign.left,
      double letterSpacing = 0.0,
      String? family,
    }) {
      children.add(
        CanvasNode(
          id: nextId(),
          type: NodeType.text,
          x: origin.dx + x,
          y: origin.dy + y,
          width: math.max(40, w),
          height: math.max(24, h),
          parentId: frameId,
          pageId: pageId,
          payload: TextPayload(
            text: text,
            fontFamily: family ?? spec.fontFamily,
            fontSize: fontSize,
            fontWeight: weight,
            color: color,
            textAlign: align,
            letterSpacing: letterSpacing,
            lineHeight: 1.18,
          ),
        ),
      );
    }

    void addBox({
      required double x,
      required double y,
      required double w,
      required double h,
      required Color fill,
      Color? stroke,
      double radius = 10,
      String label = '',
      Color? labelColor,
      NodeType type = NodeType.rectangle,
    }) {
      children.add(
        CanvasNode(
          id: nextId(),
          type: type,
          x: origin.dx + x,
          y: origin.dy + y,
          width: w,
          height: h,
          parentId: frameId,
          pageId: pageId,
          payload: ShapePayload(
            fill: fill,
            stroke: stroke ?? Colors.transparent,
            strokeWidth: stroke == null ? 0.0 : 1.4,
            cornerRadius: radius,
            label: label,
            labelColor: labelColor ?? palette.ink,
          ),
        ),
      );
    }

    switch (spec.layout) {
      case CanvaLayoutKind.logoMark:
        final ringSize = baseUnit * 0.48;
        addBox(
          x: (frameW - ringSize) / 2,
          y: frameH * 0.18,
          w: ringSize,
          h: ringSize,
          fill: palette.surface,
          stroke: palette.accent,
          type: NodeType.ellipse,
        );
        addText(
          text: spec.headline,
          x: padX,
          y: frameH * 0.18 + ringSize * 0.30,
          w: contentW,
          h: ringSize * 0.40,
          fontSize: baseUnit * 0.16,
          weight: FontWeight.w800,
          color: palette.ink,
          align: TextAlign.center,
          letterSpacing: 3.0,
        );
        addText(
          text: spec.subtitle,
          x: padX,
          y: frameH * 0.72,
          w: contentW,
          h: 32,
          fontSize: subFont * 0.95,
          weight: FontWeight.w600,
          color: palette.muted,
          align: TextAlign.center,
          letterSpacing: 2.5,
        );
      case CanvaLayoutKind.businessCard:
        addBox(x: 0, y: 0, w: 10, h: frameH, fill: palette.accent, radius: 0);
        addText(
          text: spec.tag,
          x: padX,
          y: frameH * 0.22,
          w: contentW,
          h: 24,
          fontSize: subFont * 0.78,
          weight: FontWeight.w700,
          color: palette.accent,
          letterSpacing: 2.0,
        );
        addText(
          text: spec.headline,
          x: padX,
          y: frameH * 0.34,
          w: contentW,
          h: hFont * 1.4,
          fontSize: hFont * 1.15,
          weight: FontWeight.w700,
          color: palette.ink,
        );
        addText(
          text: spec.subtitle,
          x: padX,
          y: frameH * 0.72,
          w: contentW,
          h: 30,
          fontSize: subFont * 0.92,
          color: palette.muted,
        );
      case CanvaLayoutKind.elegantInvite:
      case CanvaLayoutKind.certificate:
        addBox(
          x: padX * 0.6,
          y: padY * 0.6,
          w: frameW - padX * 1.2,
          h: frameH - padY * 1.2,
          fill: Colors.transparent,
          stroke: palette.accent.withValues(alpha: 0.65),
          radius: 4,
        );
        addText(
          text: spec.tag,
          x: padX,
          y: frameH * 0.20,
          w: contentW,
          h: 26,
          fontSize: subFont * 0.78,
          weight: FontWeight.w700,
          color: palette.accent,
          align: TextAlign.center,
          letterSpacing: 2.4,
        );
        addText(
          text: spec.headline,
          x: padX,
          y: frameH * 0.38,
          w: contentW,
          h: hFont * 2.1,
          fontSize: hFont * 1.25,
          weight: FontWeight.w700,
          color: palette.ink,
          align: TextAlign.center,
        );
        addText(
          text: spec.subtitle,
          x: padX,
          y: frameH * 0.68,
          w: contentW,
          h: 52,
          fontSize: subFont * 0.95,
          color: palette.muted,
          align: TextAlign.center,
        );
      case CanvaLayoutKind.minimalResume:
        addBox(
          x: 0,
          y: 0,
          w: frameW * 0.32,
          h: frameH,
          fill: palette.surface,
          radius: 0,
        );
        addText(
          text: spec.headline,
          x: padX * 0.7,
          y: padY,
          w: frameW * 0.28,
          h: hFont * 1.4,
          fontSize: hFont * 0.9,
          weight: FontWeight.w700,
          color: palette.ink,
        );
        addText(
          text: spec.tag,
          x: padX * 0.7,
          y: padY + hFont * 1.4,
          w: frameW * 0.28,
          h: 24,
          fontSize: subFont * 0.7,
          weight: FontWeight.w700,
          color: palette.accent,
          letterSpacing: 1.4,
        );
        for (int i = 0; i < spec.items.length; i++) {
          final top =
              padY + i * ((frameH - padY * 2) / math.max(1, spec.items.length));
          addText(
            text: spec.items[i].toUpperCase(),
            x: frameW * 0.37,
            y: top,
            w: frameW * 0.56,
            h: 24,
            fontSize: subFont * 0.85,
            weight: FontWeight.w700,
            color: palette.accent,
            letterSpacing: 1.4,
          );
          addBox(
            x: frameW * 0.37,
            y: top + 28,
            w: frameW * 0.55,
            h: 58,
            fill: palette.surface.withValues(alpha: 0.65),
            radius: 6,
            label: 'Add details here',
            labelColor: palette.muted,
          );
        }
      case CanvaLayoutKind.kpiShowcase:
      case CanvaLayoutKind.comparison:
      case CanvaLayoutKind.processSteps:
      case CanvaLayoutKind.menuList:
        addText(
          text: spec.tag,
          x: padX,
          y: padY,
          w: contentW,
          h: 22,
          fontSize: subFont * 0.78,
          weight: FontWeight.w700,
          color: palette.accent,
          letterSpacing: 1.8,
        );
        addText(
          text: spec.headline,
          x: padX,
          y: padY + 28,
          w: contentW,
          h: hFont * 1.5,
          fontSize: hFont * 0.92,
          weight: FontWeight.w700,
          color: palette.ink,
        );
        final count = math.max(1, spec.items.length);
        final vertical =
            frameH >= frameW || spec.layout == CanvaLayoutKind.menuList;
        final startY = padY + 38 + hFont * 1.4;
        final availH = math.max(80.0, frameH - startY - padY);
        for (int i = 0; i < count; i++) {
          final bx = vertical ? padX : padX + i * ((contentW + 14) / count);
          final by = vertical ? startY + i * ((availH + 10) / count) : startY;
          final bw = vertical
              ? contentW
              : (contentW - 14 * (count - 1)) / count;
          final bh = vertical ? (availH - 10 * (count - 1)) / count : availH;
          addBox(
            x: bx,
            y: by,
            w: bw,
            h: bh,
            fill: palette.surface,
            radius: 10,
            label: spec.items[i],
            labelColor: palette.ink,
          );
        }
      default:
        // heroCover, splitEditorial, socialPromo, tallStory, boldPoster, videoTitle
        addBox(
          x: padX,
          y: padY,
          w: math.min(168.0, contentW * 0.52),
          h: 28,
          fill: palette.accent.withValues(alpha: 0.16),
          radius: 999,
          label: spec.tag,
          labelColor: palette.accent,
        );
        addText(
          text: spec.headline,
          x: padX,
          y: frameH * 0.30,
          w: contentW,
          h: hFont * 2.6,
          fontSize: hFont * 1.15,
          weight: FontWeight.w700,
          color: palette.ink,
        );
        if (spec.subtitle.isNotEmpty) {
          addText(
            text: spec.subtitle,
            x: padX,
            y: frameH * 0.68,
            w: contentW * 0.88,
            h: subFont * 3.0,
            fontSize: subFont,
            color: palette.muted,
          );
        }
    }

    return [frame, ...children];
  }

  /// Curated multi-slide presentation and social carousel packs.
  static const List<CanvaDeckPackSpec> deckPacks = [
    CanvaDeckPackSpec(
      id: 'pack-startup-pitch',
      title: 'Startup Pitch Pack',
      subtitle:
          '5 cohesive slides: Cover, Problem/Solution, Metrics, Roadmap, CTA',
      category: CanvaTemplateCategory.presentations,
      palette: CanvaTemplatePalette.midnight,
      keywords: ['pitch', 'startup', 'deck', 'investor', 'slides'],
      slides: [
        CanvaTemplateSpec(
          id: 'pack-pitch-1',
          title: '01 Cover',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.heroCover,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.midnight,
          tag: 'PITCH DECK',
          headline: 'Product & Market Vision',
          subtitle: 'Overview, customer problem, traction, and roadmap',
        ),
        CanvaTemplateSpec(
          id: 'pack-pitch-2',
          title: '02 Problem & Solution',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.comparison,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.midnight,
          tag: 'WHY NOW',
          headline: 'From Friction to Clarity',
          items: ['Current Bottleneck', 'Our Approach'],
        ),
        CanvaTemplateSpec(
          id: 'pack-pitch-3',
          title: '03 Key Metrics',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.kpiShowcase,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.midnight,
          tag: 'TRACTION',
          headline: 'Quarterly Momentum',
          items: ['Active Teams', 'Retention', 'Cycle Speed'],
        ),
        CanvaTemplateSpec(
          id: 'pack-pitch-4',
          title: '04 Execution Plan',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.processSteps,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.midnight,
          tag: 'ROADMAP',
          headline: 'Next Three Milestones',
          items: ['Q1 Foundation', 'Q2 Expansion', 'Q3 Scale'],
        ),
        CanvaTemplateSpec(
          id: 'pack-pitch-5',
          title: '05 Closing',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.heroCover,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.midnight,
          tag: 'THANK YOU',
          headline: 'Questions & Discussion',
          subtitle: 'Contact details and next steps',
        ),
      ],
    ),
    CanvaDeckPackSpec(
      id: 'pack-product-launch',
      title: 'Product Launch Deck',
      subtitle:
          '4 slides for release announcements, highlights, and next actions',
      category: CanvaTemplateCategory.presentations,
      palette: CanvaTemplatePalette.cobalt,
      keywords: ['launch', 'release', 'product', 'announcement'],
      slides: [
        CanvaTemplateSpec(
          id: 'pack-launch-1',
          title: '01 Launch Hero',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.heroCover,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.cobalt,
          fontFamily: 'Poppins',
          tag: 'RELEASE',
          headline: 'Introducing the New Release',
          subtitle: 'Designed for speed, clarity, and team alignment',
        ),
        CanvaTemplateSpec(
          id: 'pack-launch-2',
          title: '02 Core Capabilities',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.kpiShowcase,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.cobalt,
          fontFamily: 'Poppins',
          tag: 'WHAT IS NEW',
          headline: 'Three Focus Pillars',
          items: ['Workflow', 'Collaboration', 'Export'],
        ),
        CanvaTemplateSpec(
          id: 'pack-launch-3',
          title: '03 Before & After',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.comparison,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.cobalt,
          fontFamily: 'Poppins',
          tag: 'COMPARISON',
          headline: 'Simplified Team Handoff',
          items: ['Manual Handoff', 'Unified Workspace'],
        ),
        CanvaTemplateSpec(
          id: 'pack-launch-4',
          title: '04 Rollout Plan',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.processSteps,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.cobalt,
          fontFamily: 'Poppins',
          tag: 'ROLLOUT',
          headline: 'Adoption Timeline',
          items: ['Beta Cohort', 'Team Onboarding', 'General Release'],
        ),
      ],
    ),
    CanvaDeckPackSpec(
      id: 'pack-workshop-sprint',
      title: 'Workshop & Sprint Pack',
      subtitle: '4 slides for facilitation, design sprints, and team retros',
      category: CanvaTemplateCategory.presentations,
      palette: CanvaTemplatePalette.forest,
      keywords: ['workshop', 'sprint', 'retro', 'team', 'agenda'],
      slides: [
        CanvaTemplateSpec(
          id: 'pack-ws-1',
          title: '01 Session Intro',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.heroCover,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.forest,
          tag: 'WORKSHOP',
          headline: 'Team Alignment Session',
          subtitle: 'Goals, working agreements, and expected outcomes',
        ),
        CanvaTemplateSpec(
          id: 'pack-ws-2',
          title: '02 Agenda',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.processSteps,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.forest,
          tag: 'AGENDA',
          headline: 'Session Structure',
          items: ['01 Context', '02 Ideation', '03 Prioritization'],
        ),
        CanvaTemplateSpec(
          id: 'pack-ws-3',
          title: '03 Breakout Prompts',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.comparison,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.forest,
          tag: 'BREAKOUT',
          headline: 'Key Questions to Answer',
          items: ['What Worked Well', 'What Needs Focus'],
        ),
        CanvaTemplateSpec(
          id: 'pack-ws-4',
          title: '04 Action Items',
          category: CanvaTemplateCategory.presentations,
          layout: CanvaLayoutKind.kpiShowcase,
          formatLabel: 'Presentation 16:9',
          widthPx: 1920,
          heightPx: 1080,
          palette: CanvaTemplatePalette.forest,
          tag: 'OWNERSHIP',
          headline: 'Agreed Next Steps',
          items: ['Owner & Scope', 'Target Date', 'Check-In'],
        ),
      ],
    ),
    CanvaDeckPackSpec(
      id: 'pack-linkedin-carousel',
      title: 'Social Carousel Pack',
      subtitle:
          '4 portrait 4:5 slides ready for LinkedIn & Instagram carousels',
      category: CanvaTemplateCategory.socialMedia,
      palette: CanvaTemplatePalette.creamEditorial,
      keywords: ['carousel', 'social', 'linkedin', 'instagram', 'portrait'],
      slides: [
        CanvaTemplateSpec(
          id: 'pack-car-1',
          title: '01 Hook Cover',
          category: CanvaTemplateCategory.socialMedia,
          layout: CanvaLayoutKind.heroCover,
          formatLabel: 'Portrait Post 4:5',
          widthPx: 1080,
          heightPx: 1350,
          palette: CanvaTemplatePalette.creamEditorial,
          fontFamily: 'Playfair Display',
          tag: 'SWIPE GUIDE',
          headline: 'Clear Visual Hierarchy',
          subtitle: 'Four practical layout principles for readable slides',
        ),
        CanvaTemplateSpec(
          id: 'pack-car-2',
          title: '02 Core Principles',
          category: CanvaTemplateCategory.socialMedia,
          layout: CanvaLayoutKind.processSteps,
          formatLabel: 'Portrait Post 4:5',
          widthPx: 1080,
          heightPx: 1350,
          palette: CanvaTemplatePalette.creamEditorial,
          fontFamily: 'Playfair Display',
          tag: 'FRAMEWORK',
          headline: 'Three Building Blocks',
          items: ['Focal Point', 'Contrast', 'Whitespace'],
        ),
        CanvaTemplateSpec(
          id: 'pack-car-3',
          title: '03 Contrast Check',
          category: CanvaTemplateCategory.socialMedia,
          layout: CanvaLayoutKind.comparison,
          formatLabel: 'Portrait Post 4:5',
          widthPx: 1080,
          heightPx: 1350,
          palette: CanvaTemplatePalette.creamEditorial,
          fontFamily: 'Playfair Display',
          tag: 'CHECKLIST',
          headline: 'Common Pitfalls',
          items: ['Crowded Copy', 'Intentional Grouping'],
        ),
        CanvaTemplateSpec(
          id: 'pack-car-4',
          title: '04 Takeaway',
          category: CanvaTemplateCategory.socialMedia,
          layout: CanvaLayoutKind.heroCover,
          formatLabel: 'Portrait Post 4:5',
          widthPx: 1080,
          heightPx: 1350,
          palette: CanvaTemplatePalette.creamEditorial,
          fontFamily: 'Playfair Display',
          tag: 'SAVE FOR LATER',
          headline: 'Apply on Your Next Deck',
          subtitle: 'Duplicate and adapt any block in seconds',
        ),
      ],
    ),
  ];

  static List<CanvaDeckPackSpec> filterDeckPacks({
    CanvaTemplateCategory category = CanvaTemplateCategory.all,
    String query = '',
  }) {
    final q = query.trim().toLowerCase();
    return deckPacks
        .where((pack) {
          if (category != CanvaTemplateCategory.all &&
              pack.category != category) {
            return false;
          }
          if (q.isEmpty) return true;
          return pack.title.toLowerCase().contains(q) ||
              pack.subtitle.toLowerCase().contains(q) ||
              pack.keywords.any((k) => k.toLowerCase().contains(q));
        })
        .toList(growable: false);
  }

  /// Composes all slides in [pack] sequentially from left to right.
  static List<CanvasNode> composePack({
    required CanvaDeckPackSpec pack,
    CanvaTemplatePalette? paletteOverride,
    required List<CanvasNode> existingFrames,
    required Offset fallbackCenterWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    final runningFrames = List<CanvasNode>.from(existingFrames);
    final allNodes = <CanvasNode>[];
    for (final slideSpec in pack.slides) {
      final composed = compose(
        spec: slideSpec,
        paletteOverride: paletteOverride ?? pack.palette,
        existingFrames: runningFrames,
        fallbackCenterWorld: fallbackCenterWorld,
        pageId: pageId,
        generateId: generateId,
      );
      if (composed.isNotEmpty) {
        runningFrames.add(composed.first);
        allNodes.addAll(composed);
      }
    }
    return allNodes;
  }
}
