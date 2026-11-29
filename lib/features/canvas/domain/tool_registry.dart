import 'package:flutter/material.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Immutable metadata describing a single canvas tool for registries, search,
/// quick-launchers, and toolbar customization.
@immutable
class CanvasToolDescriptor {
  final CanvasTool tool;
  final String categoryId;
  final String categoryTitle;
  final IconData icon;
  final String label;
  final String description;
  final String? shortcut;
  final List<String> keywords;
  final bool defaultPinned;
  final bool requiresCollaboration;

  const CanvasToolDescriptor({
    required this.tool,
    required this.categoryId,
    required this.categoryTitle,
    required this.icon,
    required this.label,
    required this.description,
    this.shortcut,
    this.keywords = const [],
    this.defaultPinned = false,
    this.requiresCollaboration = false,
  });
}

/// Central catalog of all [CanvasTool] entries with search and default pin helpers.
abstract final class CanvasToolRegistry {
  static const List<CanvasToolDescriptor> all = [
    // Navigation
    CanvasToolDescriptor(
      tool: CanvasTool.select,
      categoryId: 'pointer',
      categoryTitle: 'Navigation',
      icon: Icons.near_me_outlined,
      label: 'Select',
      description: 'Select, move, resize, and edit objects on the canvas.',
      shortcut: 'V',
      keywords: ['pointer', 'cursor', 'move', 'pick', 'arrow'],
      defaultPinned: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.hand,
      categoryId: 'pointer',
      categoryTitle: 'Navigation',
      icon: Icons.pan_tool_outlined,
      label: 'Hand / Pan',
      description: 'Pan and navigate freely across the canvas.',
      shortcut: 'H',
      keywords: ['pan', 'grab', 'scroll', 'navigate', 'move'],
    ),

    // Shapes & Links
    CanvasToolDescriptor(
      tool: CanvasTool.frame,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.crop_free,
      label: 'Frame Container',
      description: 'Group content into an artboard or presentation frame.',
      shortcut: 'F',
      keywords: ['artboard', 'slide', 'section', 'group', 'container'],
      defaultPinned: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.rectangle,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.crop_square,
      label: 'Rectangle',
      description: 'Draw a rectangle or square shape.',
      shortcut: 'R',
      keywords: ['box', 'square', 'rect', 'shape', 'card'],
      defaultPinned: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.ellipse,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.circle_outlined,
      label: 'Ellipse',
      description: 'Draw an ellipse or circle shape.',
      shortcut: 'O',
      keywords: ['circle', 'oval', 'round', 'shape'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.diamond,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.change_history,
      label: 'Diamond (Decision)',
      description: 'Add a diamond decision node for flowcharts.',
      keywords: ['decision', 'rhombus', 'flowchart', 'branch', 'condition'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.cylinder,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.storage_outlined,
      label: 'Cylinder (Database)',
      description: 'Add a database or storage cylinder shape.',
      keywords: ['database', 'db', 'storage', 'data', 'datastore'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.parallelogram,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.view_sidebar_outlined,
      label: 'Data / IO',
      description: 'Add a parallelogram input/output shape.',
      keywords: ['parallelogram', 'input', 'output', 'io', 'flowchart'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.line,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.horizontal_rule,
      label: 'Line',
      description: 'Draw a straight line segment.',
      shortcut: 'L',
      keywords: ['stroke', 'divider', 'rule', 'segment'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.arrow,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.arrow_right_alt,
      label: 'Arrow',
      description: 'Draw a directional arrow between points.',
      shortcut: 'A',
      keywords: ['pointer', 'direction', 'vector', 'line'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.connector,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: Icons.hub_outlined,
      label: 'Smart Connector',
      description: 'Connect nodes with auto-routed smart edges.',
      shortcut: 'C',
      keywords: ['edge', 'link', 'wire', 'flow', 'route', 'line'],
      defaultPinned: true,
    ),

    // Diagrams
    CanvasToolDescriptor(
      tool: CanvasTool.mindMap,
      categoryId: 'diagrams',
      categoryTitle: 'Diagrams',
      icon: Icons.account_tree,
      label: 'Mind Map',
      description: 'Create branching mind maps with keyboard Tab/Enter flow.',
      keywords: ['mindmap', 'brainstorm', 'tree', 'branch', 'ideas', 'topic'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.diagramShape,
      categoryId: 'diagrams',
      categoryTitle: 'Diagrams',
      icon: Icons.category_outlined,
      label: 'Native Diagram Shapes',
      description: 'Insert architecture, UML, and flowchart diagram shapes.',
      keywords: ['uml', 'flowchart', 'architecture', 'stencil', 'nodes'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.mermaid,
      categoryId: 'diagrams',
      categoryTitle: 'Diagrams',
      icon: Icons.account_tree_outlined,
      label: 'Mermaid Diagram',
      description: 'Create and edit diagrams from Mermaid markup.',
      keywords: ['code', 'sequence', 'graph', 'er', 'gantt', 'syntax'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.aiFlowNode,
      categoryId: 'diagrams',
      categoryTitle: 'Diagrams',
      icon: Icons.auto_awesome,
      label: 'AI Flow',
      description:
          'Chain canvas inputs through an AI prompt node to generate structured outputs.',
      keywords: [
        'ai',
        'flow',
        'prompt',
        'workflow',
        'generate',
        'summarize',
        'node',
      ],
    ),

    // Charts
    CanvasToolDescriptor(
      tool: CanvasTool.chart,
      categoryId: 'charts',
      categoryTitle: 'Charts',
      icon: Icons.bar_chart,
      label: 'Chart',
      description: 'Insert bar, line, pie, and other data visualizations.',
      keywords: ['graph', 'plot', 'bar', 'pie', 'analytics', 'data'],
    ),

    // Draw & Vector
    CanvasToolDescriptor(
      tool: CanvasTool.drawingPaper,
      categoryId: 'creative',
      categoryTitle: 'Draw & Vector',
      icon: Icons.note_add_outlined,
      label: 'Drawing Paper Studio',
      description: 'Create a dedicated drawing paper surface on the canvas.',
      keywords: ['paper', 'sheet', 'sketchpad', 'studio', 'draw'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.brush,
      categoryId: 'creative',
      categoryTitle: 'Draw & Vector',
      icon: Icons.draw_outlined,
      label: 'Brush / Freehand',
      description: 'Sketch freehand strokes with ink, marker, or eraser.',
      shortcut: 'B',
      keywords: ['draw', 'freehand', 'ink', 'sketch', 'paint', 'stylus'],
      defaultPinned: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.pen,
      categoryId: 'creative',
      categoryTitle: 'Draw & Vector',
      icon: Icons.colorize,
      label: 'Vector Pen Tool',
      description: 'Plot precision Bezier vector paths and curves.',
      shortcut: 'P',
      keywords: ['bezier', 'path', 'curve', 'vector', 'anchor'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.sketchCard,
      categoryId: 'creative',
      categoryTitle: 'Draw & Vector',
      icon: Icons.gesture_outlined,
      label: 'Sketch Card',
      description: 'Place an inline sketch card for quick visual notes.',
      keywords: ['doodle', 'handwriting', 'card', 'draw'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.annotate,
      categoryId: 'creative',
      categoryTitle: 'Draw & Vector',
      icon: Icons.push_pin_outlined,
      label: 'Annotate Image',
      description: 'Pin numbered callouts and annotations onto assets.',
      keywords: ['pin', 'callout', 'markup', 'review', 'note'],
    ),

    // Text & Notes
    CanvasToolDescriptor(
      tool: CanvasTool.text,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: Icons.title,
      label: 'Text',
      description: 'Add headings, labels, or formatted text blocks.',
      shortcut: 'T',
      keywords: ['type', 'typography', 'heading', 'label', 'font'],
      defaultPinned: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.stickyNote,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: Icons.sticky_note_2_outlined,
      label: 'Sticky Note',
      description: 'Drop a sticky note for brainstorming and ideation.',
      shortcut: 'N',
      keywords: ['postit', 'post-it', 'note', 'brainstorm', 'idea'],
      defaultPinned: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.stickyStack,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: Icons.sticky_note_2,
      label: 'Sticky Stack',
      description:
          'Place a reusable stack of sticky notes to pull off rapidly.',
      keywords: ['stack', 'deck', 'pile', 'postit', 'sticky', 'brainstorm'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.document,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: Icons.description_outlined,
      label: 'Document',
      description: 'Create a rich-text document card on the board.',
      keywords: ['doc', 'markdown', 'page', 'write', 'article'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.colorSwatch,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: Icons.palette_outlined,
      label: 'Color Swatch',
      description: 'Display a color token swatch with hex value.',
      keywords: ['palette', 'hex', 'brand', 'token', 'color'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.codeBlock,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: Icons.code,
      label: 'Code Block',
      description: 'Add a syntax-highlighted code snippet card.',
      keywords: ['snippet', 'syntax', 'programming', 'dart', 'json', 'sql'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.flipCard,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: Icons.flip,
      label: 'Flip Card',
      description: 'Create a two-sided card that flips on double-click.',
      keywords: ['flashcard', 'card', 'front', 'back', 'study', 'reveal'],
    ),

    // Structure
    CanvasToolDescriptor(
      tool: CanvasTool.todoList,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.checklist_outlined,
      label: 'To-do List',
      description: 'Track tasks with an interactive checklist card.',
      shortcut: 'X',
      keywords: ['checklist', 'tasks', 'checkbox', 'todo', 'action'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.tableGrid,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.table_chart_outlined,
      label: 'Table Matrix',
      description: 'Organize structured information in rows and columns.',
      shortcut: 'G',
      keywords: ['grid', 'spreadsheet', 'matrix', 'rows', 'columns'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.columnContainer,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.view_column_outlined,
      label: 'Column Card',
      description: 'Stack cards vertically in a Kanban-style column.',
      shortcut: 'U',
      keywords: ['kanban', 'list', 'lane', 'stack', 'column'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.nestedBoard,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.dashboard_customize_outlined,
      label: 'Nested Board',
      description: 'Link or embed a sub-board inside the current canvas.',
      keywords: ['subboard', 'portal', 'board', 'workspace', 'folder'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.component,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.widgets_outlined,
      label: 'Component',
      description: 'Create or instantiate reusable design components.',
      shortcut: 'K',
      keywords: ['symbol', 'reusable', 'widget', 'variant', 'instance'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.actionButton,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.smart_button_outlined,
      label: 'Action Button',
      description: 'Place an interactive shortcut button on the canvas.',
      keywords: ['shortcut', 'trigger', 'jump', 'command', 'button', 'link'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.matrix2x2,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.grid_view_outlined,
      label: '2×2 Matrix',
      description:
          'Prioritize ideas across a 2×2 impact vs. effort quadrant matrix.',
      keywords: [
        'matrix',
        '2x2',
        'quadrant',
        'prioritization',
        'impact',
        'effort',
        'eisenhower',
      ],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.timeline,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: Icons.timeline_outlined,
      label: 'Timeline / Roadmap',
      description:
          'Plan project milestones, lanes, and dependencies on a timeline.',
      keywords: [
        'timeline',
        'roadmap',
        'gantt',
        'milestone',
        'schedule',
        'quarter',
        'plan',
      ],
    ),

    // Media & Cards
    CanvasToolDescriptor(
      tool: CanvasTool.image,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.image_outlined,
      label: 'Image Asset',
      description: 'Place an image from your device or asset library.',
      shortcut: 'I',
      keywords: ['photo', 'picture', 'png', 'jpg', 'svg', 'media'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.fileCard,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.insert_drive_file_outlined,
      label: 'File Card',
      description: 'Attach a PDF or file reference card to the canvas.',
      keywords: ['pdf', 'attachment', 'upload', 'document', 'file'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.model3d,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.view_in_ar_outlined,
      label: '3D Model (GLB)',
      description: 'Import or generate an interactive 3D GLB model.',
      keywords: ['3d', 'glb', 'gltf', 'mesh', 'ar', 'object'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.linkCard,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.link_outlined,
      label: 'Link Card',
      description: 'Add a web bookmark card with preview metadata.',
      keywords: ['url', 'bookmark', 'web', 'website', 'hyperlink'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.videoCard,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.videocam_outlined,
      label: 'Video Card',
      description: 'Embed and play a video clip directly on the board.',
      keywords: ['movie', 'clip', 'mp4', 'playback', 'media'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.audioCard,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.audiotrack_outlined,
      label: 'Audio Card',
      description: 'Place an audio recording or soundtrack player.',
      keywords: ['sound', 'music', 'voice', 'mp3', 'podcast'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.mapCard,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.map_outlined,
      label: 'Map Location',
      description: 'Pin a geographic location card onto the board.',
      keywords: ['location', 'place', 'geo', 'coordinates', 'address'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.embed,
      categoryId: 'media',
      categoryTitle: 'Media & Cards',
      icon: Icons.smart_display_outlined,
      label: 'Embed Media',
      description: 'Embed interactive web content via iframe or URL.',
      keywords: ['iframe', 'youtube', 'figma', 'web', 'widget'],
    ),

    // Feedback
    CanvasToolDescriptor(
      tool: CanvasTool.comment,
      categoryId: 'collab',
      categoryTitle: 'Feedback',
      icon: Icons.chat_bubble_outline,
      label: 'Comment',
      description: 'Leave threaded feedback comments for collaborators.',
      shortcut: 'M',
      keywords: ['feedback', 'review', 'thread', 'discuss', 'chat'],
      requiresCollaboration: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.poll,
      categoryId: 'collab',
      categoryTitle: 'Feedback',
      icon: Icons.poll_outlined,
      label: 'Poll',
      description: 'Run a live team poll with instant vote bars.',
      keywords: ['poll', 'vote', 'survey', 'feedback', 'engage', 'question'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.alignmentScale,
      categoryId: 'collab',
      categoryTitle: 'Feedback',
      icon: Icons.linear_scale_outlined,
      label: 'Alignment Scale',
      description: 'Gauge team alignment along a continuous consensus scale.',
      keywords: [
        'alignment',
        'scale',
        'consensus',
        'slider',
        'spectrum',
        'engage',
      ],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.spinnerWheel,
      categoryId: 'collab',
      categoryTitle: 'Feedback',
      icon: Icons.casino_outlined,
      label: 'Spinner Wheel',
      description: 'Spin a wheel to pick a random participant or option.',
      keywords: ['spinner', 'wheel', 'random', 'picker', 'raffle', 'engage'],
    ),
  ];

  static final Map<CanvasTool, CanvasToolDescriptor> _byToolMap = {
    for (final descriptor in all) descriptor.tool: descriptor,
  };

  /// Sensible default pinned tools for quick access.
  static List<CanvasTool> get defaultPinnedTools => const [
    CanvasTool.select,
    CanvasTool.stickyNote,
    CanvasTool.text,
    CanvasTool.rectangle,
    CanvasTool.connector,
    CanvasTool.brush,
    CanvasTool.frame,
  ];

  /// Returns the descriptor for [tool], or `null` if not registered.
  static CanvasToolDescriptor? byTool(CanvasTool tool) => _byToolMap[tool];

  /// Searches registered tools using case-insensitive exact, prefix, substring,
  /// and fuzzy subsequence matching across label, description, categoryTitle,
  /// shortcut, and keywords. Exact and prefix matches are ranked first.
  static List<CanvasToolDescriptor> search(
    String query, {
    bool includeCollaboration = true,
  }) {
    final normalized = query.trim().toLowerCase();
    final eligible = all
        .where(
          (descriptor) =>
              includeCollaboration || !descriptor.requiresCollaboration,
        )
        .toList(growable: false);

    if (normalized.isEmpty) {
      return eligible;
    }

    final scored = <(CanvasToolDescriptor, int, int)>[];
    for (var i = 0; i < eligible.length; i++) {
      final descriptor = eligible[i];
      final score = _scoreDescriptor(descriptor, normalized);
      if (score > 0) {
        scored.add((descriptor, score, i));
      }
    }

    scored.sort((a, b) {
      final scoreCompare = b.$2.compareTo(a.$2);
      if (scoreCompare != 0) return scoreCompare;
      return a.$3.compareTo(b.$3);
    });

    return [for (final entry in scored) entry.$1];
  }

  static int _scoreDescriptor(CanvasToolDescriptor descriptor, String query) {
    final fullScore = _scoreTerm(descriptor, query);
    if (fullScore > 0) {
      return fullScore;
    }

    final tokens = query
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);
    if (tokens.length <= 1) {
      return 0;
    }

    var total = 0;
    for (final token in tokens) {
      final tokenScore = _scoreTerm(descriptor, token);
      if (tokenScore == 0) {
        return 0;
      }
      total += tokenScore;
    }
    return (total / tokens.length).round();
  }

  static int _scoreTerm(CanvasToolDescriptor descriptor, String term) {
    final label = descriptor.label.toLowerCase();
    final shortcut = descriptor.shortcut?.toLowerCase();
    final category = descriptor.categoryTitle.toLowerCase();
    final description = descriptor.description.toLowerCase();

    if (label == term) return 100;
    if (shortcut != null && shortcut == term) return 95;
    if (label.startsWith(term)) return 85;

    for (final keyword in descriptor.keywords) {
      final lowerKeyword = keyword.toLowerCase();
      if (lowerKeyword == term) return 80;
    }

    final labelWords = label.split(RegExp(r'[\s/\-()]+'));
    if (labelWords.any((word) => word.startsWith(term))) {
      return 72;
    }

    for (final keyword in descriptor.keywords) {
      final lowerKeyword = keyword.toLowerCase();
      if (lowerKeyword.startsWith(term)) return 68;
    }

    if (label.contains(term)) return 60;

    for (final keyword in descriptor.keywords) {
      if (keyword.toLowerCase().contains(term)) return 52;
    }

    if (category.startsWith(term)) return 44;
    if (category.contains(term)) return 38;
    if (description.contains(term)) return 28;

    if (term.length >= 2 && _isSubsequence(term, label)) {
      return 18;
    }
    if (term.length >= 2 &&
        descriptor.keywords.any(
          (keyword) => _isSubsequence(term, keyword.toLowerCase()),
        )) {
      return 14;
    }

    return 0;
  }

  static bool _isSubsequence(String needle, String haystack) {
    var needleIndex = 0;
    for (var i = 0; i < haystack.length && needleIndex < needle.length; i++) {
      if (haystack.codeUnitAt(i) == needle.codeUnitAt(needleIndex)) {
        needleIndex++;
      }
    }
    return needleIndex == needle.length;
  }
}
