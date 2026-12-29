import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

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
  final bool showInCompactCatalog;
  final String? variantGroupLabel;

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
    this.showInCompactCatalog = false,
    this.variantGroupLabel,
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
      icon: LucideIcons.navigation,
      label: 'Select',
      description: 'Select, move, resize, and edit objects on the canvas.',
      shortcut: 'V',
      keywords: ['pointer', 'cursor', 'move', 'pick', 'arrow'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.hand,
      categoryId: 'pointer',
      categoryTitle: 'Navigation',
      icon: LucideIcons.hand,
      label: 'Hand / Pan',
      description: 'Pan and navigate freely across the canvas.',
      shortcut: 'H',
      keywords: ['pan', 'grab', 'scroll', 'navigate', 'move'],
    ),

    // Shapes & Links
    CanvasToolDescriptor(
      tool: CanvasTool.frame,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.focus,
      label: 'Frame Container',
      description: 'Group content into an artboard or presentation frame.',
      shortcut: 'F',
      keywords: ['artboard', 'slide', 'section', 'group', 'container'],
      defaultPinned: true,
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.rectangle,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.square,
      label: 'Shape',
      description:
          'Unified Figma & diagram shape with magnetic arrow anchors and morph presets.',
      shortcut: 'R',
      keywords: [
        'box',
        'square',
        'rect',
        'rectangle',
        'ellipse',
        'circle',
        'diamond',
        'cylinder',
        'shape',
        'diagram',
        'flowchart',
        'uml',
        'bpmn',
        'card',
      ],
      defaultPinned: true,
      showInCompactCatalog: true,
      variantGroupLabel: 'Figma + Draw.io Shapes',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.ellipse,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: LucideIcons.circle,
      label: 'Ellipse',
      description: 'Draw an ellipse or circle shape.',
      shortcut: 'O',
      keywords: ['circle', 'oval', 'round', 'shape'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.diamond,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: LucideIcons.diamond,
      label: 'Diamond (Decision)',
      description: 'Add a diamond decision node for flowcharts.',
      keywords: ['decision', 'rhombus', 'flowchart', 'branch', 'condition'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.cylinder,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: LucideIcons.database,
      label: 'Cylinder (Database)',
      description: 'Add a database or storage cylinder shape.',
      keywords: ['database', 'db', 'storage', 'data', 'datastore'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.parallelogram,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: LucideIcons.arrowRightLeft,
      label: 'Data / IO',
      description: 'Add a parallelogram input/output shape.',
      keywords: ['parallelogram', 'input', 'output', 'io', 'flowchart'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.line,
      categoryId: 'shapes',
      categoryTitle: 'Shapes & Links',
      icon: LucideIcons.minus,
      label: 'Line',
      description: 'Draw a straight line segment.',
      shortcut: 'L',
      keywords: ['stroke', 'divider', 'rule', 'segment'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.arrow,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.arrowUpRight,
      label: 'Arrow',
      description:
          'Draw single- or multi-point curved arrows, straight lines, and magnetic connectors.',
      shortcut: 'A',
      keywords: [
        'pointer',
        'direction',
        'vector',
        'line',
        'connector',
        'smart connector',
        'edge',
        'link',
        'curve',
        'polyline',
      ],
      defaultPinned: true,
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.connector,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.route,
      label: 'Smart Connector',
      description: 'Connect nodes with auto-routed smart edges.',
      shortcut: 'C',
      keywords: ['edge', 'link', 'wire', 'flow', 'route', 'line'],
    ),

    // Diagrams
    CanvasToolDescriptor(
      tool: CanvasTool.mindMap,
      categoryId: 'diagrams',
      categoryTitle: 'Diagrams',
      icon: LucideIcons.waypoints,
      label: 'Diagram',
      description:
          'Create Mind Maps, Mermaid syntax diagrams, or AI Flow workflows.',
      keywords: [
        'mindmap',
        'brainstorm',
        'tree',
        'branch',
        'mermaid',
        'ai flow',
        'workflow',
      ],
      showInCompactCatalog: true,
      variantGroupLabel: 'Mind Map / Mermaid / AI Flow',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.diagramShape,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.shapes,
      label: 'Diagram Shape Preset',
      description:
          'Draw using editable polygons, stars, flowchart, UML, BPMN, and network presets.',
      keywords: [
        'polygon',
        'star',
        'uml',
        'flowchart',
        'architecture',
        'stencil',
        'nodes',
      ],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.mermaid,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.workflow,
      label: 'Mermaid Diagram',
      description: 'Create and edit diagrams from Mermaid markup.',
      keywords: ['code', 'sequence', 'graph', 'er', 'gantt', 'syntax'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.aiFlowNode,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.sparkles,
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

    // Charts & Math
    CanvasToolDescriptor(
      tool: CanvasTool.chart,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.chartBar,
      label: 'Chart',
      description: 'Insert bar, line, pie, donut, area, or KPI visualizations.',
      keywords: ['graph', 'plot', 'bar', 'pie', 'analytics', 'data'],
      showInCompactCatalog: true,
      variantGroupLabel: 'Bar / Line / Pie / KPI',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.mathNode,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.squareFunction,
      label: 'Math & Formula',
      description:
          'Add interactive equations, calculations, and live formulas.',
      keywords: ['math', 'formula', 'equation', 'calc', 'sigma', 'latex'],
      showInCompactCatalog: true,
    ),

    // Draw & Vector (Separated into dedicated Drawing Studio workspace)
    CanvasToolDescriptor(
      tool: CanvasTool.drawingPaper,
      categoryId: 'drawing_studio',
      categoryTitle: 'Drawing Studio',
      icon: LucideIcons.bookOpen,
      label: 'Drawing Paper Studio',
      description:
          'Open full-page Affinity & Procreate-inspired Drawing Studio.',
      keywords: [
        'paper',
        'sheet',
        'sketchpad',
        'studio',
        'draw',
        'affinity',
        'procreate',
      ],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.brush,
      categoryId: 'drawing_studio',
      categoryTitle: 'Drawing Studio',
      icon: LucideIcons.paintbrush,
      label: 'Brush / Freehand',
      description:
          'Sketch freehand strokes in Drawing Studio or quick board markup.',
      shortcut: 'B',
      keywords: ['draw', 'freehand', 'ink', 'sketch', 'paint', 'stylus'],
      defaultPinned: true,
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.pen,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.penTool,
      label: 'Vector Pen Tool',
      description: 'Plot precision Bezier vector paths and curves.',
      shortcut: 'P',
      keywords: ['bezier', 'path', 'curve', 'vector', 'anchor', 'pen'],
      defaultPinned: true,
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.sketchCard,
      categoryId: 'drawing_studio',
      categoryTitle: 'Drawing Studio',
      icon: LucideIcons.squarePen,
      label: 'Sketch Card',
      description: 'Place an inline sketch card for quick visual notes.',
      keywords: ['doodle', 'handwriting', 'card', 'draw'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.annotate,
      categoryId: 'drawing_studio',
      categoryTitle: 'Drawing Studio',
      icon: LucideIcons.pin,
      label: 'Annotate Image',
      description: 'Pin numbered callouts and annotations onto assets.',
      keywords: ['pin', 'callout', 'markup', 'review', 'note'],
    ),

    // Text & Notes
    CanvasToolDescriptor(
      tool: CanvasTool.text,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.type,
      label: 'Text',
      description: 'Add headings, labels, or formatted text blocks.',
      shortcut: 'T',
      keywords: ['type', 'typography', 'heading', 'label', 'font'],
      defaultPinned: true,
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.stickyNote,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.stickyNote,
      label: 'Note Card',
      description:
          'Create Sticky Notes, Sticky Stacks, or Flip Cards that morph on canvas.',
      shortcut: 'N',
      keywords: [
        'sticky',
        'postit',
        'post-it',
        'note',
        'brainstorm',
        'idea',
        'stack',
        'flip',
      ],
      defaultPinned: true,
      showInCompactCatalog: true,
      variantGroupLabel: 'Sticky / Stack / Flip Card',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.stickyStack,
      categoryId: 'text',
      categoryTitle: 'Text & Notes',
      icon: LucideIcons.layers,
      label: 'Sticky Stack',
      description:
          'Place a reusable stack of sticky notes to pull off rapidly.',
      keywords: ['stack', 'deck', 'pile', 'postit', 'sticky', 'brainstorm'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.document,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.fileText,
      label: 'Block / Content',
      description:
          'Insert Document, Code Block, Component, Action Button, or Swatch.',
      keywords: [
        'doc',
        'markdown',
        'page',
        'code',
        'component',
        'button',
        'swatch',
      ],
      showInCompactCatalog: true,
      variantGroupLabel: 'Doc / Code / Component / Swatch',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.colorSwatch,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.palette,
      label: 'Color Swatch',
      description: 'Display a color token swatch with hex value.',
      keywords: ['palette', 'hex', 'brand', 'token', 'color'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.codeBlock,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.code,
      label: 'Code Block',
      description: 'Add a syntax-highlighted code snippet card.',
      keywords: ['snippet', 'syntax', 'programming', 'dart', 'json', 'sql'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.flipCard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.flipHorizontal2,
      label: 'Flip Card',
      description: 'Create a two-sided card that flips on double-click.',
      keywords: ['flashcard', 'card', 'front', 'back', 'study', 'reveal'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.binder,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.bookHeart,
      label: 'Binder',
      description:
          'Interactive 3D plush journal book with page-turn animations, scraps, tapes, photos, and inline editing.',
      keywords: [
        'binder',
        'book',
        'journal',
        'scrapbook',
        'diary',
        'plush',
        'stickers',
        'tapes',
        'collage',
        'buku',
      ],
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.sticker,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.sticker,
      label: 'Stickers',
      description:
          'Browse built-in ephemera, upload your own stickers, and share or use online Community elements.',
      keywords: [
        'sticker',
        'stickers',
        'stiker',
        'element',
        'elements',
        'community',
        'upload',
        'tape',
        'stamp',
        'patch',
        'scrap',
        'dekorasi',
      ],
      showInCompactCatalog: true,
    ),

    // Structure -> Unified Board
    CanvasToolDescriptor(
      tool: CanvasTool.focusTimer,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.timer,
      label: 'Focus Timer',
      description: 'Time a work session alongside your tasks.',
      keywords: ['productivity', 'planner', 'pomodoro', 'focus', 'timer'],
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.calendar,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.calendarDays,
      label: 'Calendar',
      description: 'Pick a day and schedule tasks on a monthly calendar.',
      keywords: [
        'productivity',
        'planner',
        'schedule',
        'month',
        'kalender',
        'deadline',
      ],
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.kanban,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.kanban,
      label: 'Kanban',
      description: 'Move tasks between To do, Doing and Done.',
      keywords: ['productivity', 'planner', 'board', 'tasks', 'sprint'],
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.agenda,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.listOrdered,
      label: 'Agenda',
      description: 'Group tasks by deadline and review unscheduled work.',
      keywords: ['productivity', 'planner', 'deadline', 'schedule', 'due'],
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.checklist,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.clipboardList,
      label: 'Checklist',
      description: 'Check off tasks and track completion.',
      keywords: ['productivity', 'planner', 'tasks', 'daily', 'todo'],
      showInCompactCatalog: true,
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.todoList,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.listTodo,
      label: 'To-do List',
      description: 'Track tasks with an interactive checklist card.',
      shortcut: 'X',
      keywords: ['checklist', 'tasks', 'checkbox', 'todo', 'action'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.tableGrid,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.table,
      label: 'Board & Planning',
      description:
          'Structured Table, To-do List, 2x2 Matrix, Timeline, or Sub-board.',
      shortcut: 'G',
      keywords: ['grid', 'spreadsheet', 'matrix', 'todo', 'timeline', 'board'],
      showInCompactCatalog: true,
      variantGroupLabel: 'Table / Kanban / To-do / Matrix / Timeline',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.columnContainer,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.columns3,
      label: 'Column Card',
      description: 'Stack cards vertically in a Kanban-style column.',
      shortcut: 'U',
      keywords: ['kanban', 'list', 'lane', 'stack', 'column'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.moodboard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.galleryVerticalEnd,
      label: 'Moodboard',
      description: 'Collect images, notes and checklists in a browsable stack.',
      keywords: ['gallery', 'palette', 'collection', 'stack', 'inspiration'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.nestedBoard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.folderKanban,
      label: 'Nested Board',
      description: 'Link or embed a sub-board inside the current canvas.',
      keywords: ['subboard', 'portal', 'board', 'workspace', 'folder'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.component,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.component,
      label: 'Component',
      description: 'Create or instantiate reusable design components.',
      shortcut: 'K',
      keywords: ['symbol', 'reusable', 'widget', 'variant', 'instance'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.actionButton,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.mousePointerClick,
      label: 'Action Button',
      description: 'Place an interactive shortcut button on the canvas.',
      keywords: ['shortcut', 'trigger', 'jump', 'command', 'button', 'link'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.matrix2x2,
      categoryId: 'org',
      categoryTitle: 'Structure',
      icon: LucideIcons.grid2x2,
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
      icon: LucideIcons.chartGantt,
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
      tool: CanvasTool.fileCard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.paperclip,
      label: 'Media, Link & Map',
      description:
          'Upload any image, video, audio, 3D GLB, PDF, or file, or embed links and maps.',
      shortcut: 'I',
      keywords: [
        'media',
        'image',
        'photo',
        'picture',
        'png',
        'jpg',
        'video',
        'movie',
        'clip',
        'mp4',
        'audio',
        'sound',
        'music',
        'mp3',
        '3d',
        'glb',
        'gltf',
        'pdf',
        'file',
        'attachment',
        'upload',
        'document',
        'link',
        'url',
        'bookmark',
        'web',
        'website',
        'embed',
        'iframe',
        'youtube',
        'figma',
        'map',
      ],
      showInCompactCatalog: true,
      variantGroupLabel: 'Image / Video / 3D / PDF / Embed / Map',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.mapCard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.map,
      label: 'Map Location',
      description: 'Pin a geographic location card onto the board.',
      keywords: ['location', 'place', 'geo', 'coordinates', 'address'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.image,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.image,
      label: 'Image',
      description: 'Insert an image onto the canvas.',
      keywords: ['photo', 'picture', 'png', 'jpg', 'media'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.videoCard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.video,
      label: 'Video Clip',
      description: 'Embed a video playback card onto the board.',
      keywords: ['movie', 'clip', 'mp4', 'media'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.audioCard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.audioWaveform,
      label: 'Audio Note',
      description: 'Place an audio player card on the canvas.',
      keywords: ['sound', 'music', 'mp3', 'voice', 'media'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.model3d,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.box,
      label: '3D Model',
      description: 'Import and inspect interactive GLB/GLTF 3D assets.',
      keywords: ['3d', 'glb', 'gltf', 'mesh', 'model'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.linkCard,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.link,
      label: 'Link Bookmark',
      description: 'Save a rich preview bookmark card for any URL.',
      keywords: ['url', 'web', 'website', 'bookmark'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.embed,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.appWindow,
      label: 'Browser',
      description:
          'Chrome-based browser card for search, sites, Pinterest, Figma, and videos.',
      keywords: [
        'browser',
        'chrome',
        'search',
        'iframe',
        'youtube',
        'figma',
        'pinterest',
        'web',
        'embed',
      ],
    ),

    // Feedback & Interactive Activities
    CanvasToolDescriptor(
      tool: CanvasTool.comment,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.messageSquareText,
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
      icon: LucideIcons.chartColumn,
      label: 'Engage Activity',
      description:
          'Drop interactive team Polls, Alignment Scales, or Spinner Wheels.',
      keywords: [
        'poll',
        'vote',
        'survey',
        'feedback',
        'engage',
        'question',
        'scale',
        'spinner',
      ],
      showInCompactCatalog: true,
      variantGroupLabel: 'Poll / Alignment Scale / Spinner',
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.alignmentScale,
      categoryId: 'collab',
      categoryTitle: 'Feedback',
      icon: LucideIcons.slidersHorizontal,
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
      icon: LucideIcons.refreshCw,
      label: 'Spinner Wheel',
      description: 'Spin a wheel to pick a random participant or option.',
      keywords: ['spinner', 'wheel', 'random', 'picker', 'raffle', 'engage'],
    ),

    // Drawing Studio / Markup helpers
    CanvasToolDescriptor(
      tool: CanvasTool.eraser,
      categoryId: 'drawing_studio',
      categoryTitle: 'Drawing Studio',
      icon: LucideIcons.eraser,
      label: 'Eraser',
      description: 'Sweep across strokes and shapes to erase them cleanly.',
      shortcut: 'E',
      keywords: ['erase', 'delete', 'remove', 'stroke'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.highlight,
      categoryId: 'drawing_studio',
      categoryTitle: 'Drawing Studio',
      icon: LucideIcons.highlighter,
      label: 'Highlighter',
      description:
          'Mark up canvas items with semi-transparent highlighter ink.',
      shortcut: 'Shift+D',
      keywords: ['highlight', 'marker', 'ink', 'annotate'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.laser,
      categoryId: 'canvas',
      categoryTitle: 'Canvas Tools',
      icon: LucideIcons.wandSparkles,
      label: 'Laser Pointer',
      description:
          'Draw a temporary glowing laser trail that fades out automatically.',
      shortcut: 'Shift+K',
      keywords: ['laser', 'pointer', 'present', 'trail'],
    ),
    CanvasToolDescriptor(
      tool: CanvasTool.zoom,
      categoryId: 'pointer',
      categoryTitle: 'Navigation',
      icon: LucideIcons.zoomIn,
      label: 'Zoom Tool',
      description:
          'Click to zoom in, Alt+click to zoom out, or drag a box to zoom.',
      shortcut: 'Z',
      keywords: ['zoom', 'magnify', 'fit', 'box', 'viewport'],
    ),
  ];

  static final Map<CanvasTool, CanvasToolDescriptor> _byToolMap = {
    for (final descriptor in all) descriptor.tool: descriptor,
  };

  /// Per-studio default pinned tools (4-5 tools per studio so toolbars stay
  /// uncluttered while remaining tools stay accessible in Tools & Search).
  static List<CanvasTool> defaultPinnedToolsFor(WorkspaceStudioMode mode) =>
      switch (mode) {
        WorkspaceStudioMode.canvas => const [
          CanvasTool.frame,
          CanvasTool.rectangle,
          CanvasTool.pen,
          CanvasTool.brush,
          CanvasTool.arrow,
          CanvasTool.text,
          CanvasTool.stickyNote,
        ],
        WorkspaceStudioMode.drawing => const [
          CanvasTool.brush,
          CanvasTool.highlight,
          CanvasTool.eraser,
        ],
        WorkspaceStudioMode.motion => const [
          CanvasTool.frame,
          CanvasTool.rectangle,
          CanvasTool.arrow,
          CanvasTool.text,
        ],
        WorkspaceStudioMode.dev => const [
          CanvasTool.zoom,
          CanvasTool.comment,
          CanvasTool.codeBlock,
          CanvasTool.component,
        ],
        WorkspaceStudioMode.decks => const [
          CanvasTool.frame,
          CanvasTool.rectangle,
          CanvasTool.text,
          CanvasTool.stickyNote,
        ],
        WorkspaceStudioMode.atelier => const [
          CanvasTool.select,
          CanvasTool.hand,
        ],
      };

  /// Sensible default pinned tools for the default Canvas studio.
  static List<CanvasTool> get defaultPinnedTools =>
      defaultPinnedToolsFor(WorkspaceStudioMode.canvas);

  /// Ordered tools belonging to [studioMode].
  static List<CanvasToolDescriptor> studioToolsFor(
    WorkspaceStudioMode studioMode, {
    bool includeCollaboration = true,
  }) {
    final orderedTools = switch (studioMode) {
      WorkspaceStudioMode.canvas => const <CanvasTool>[
        CanvasTool.frame,
        CanvasTool.rectangle,
        CanvasTool.pen,
        CanvasTool.brush,
        CanvasTool.highlight,
        CanvasTool.eraser,
        CanvasTool.drawingPaper,
        CanvasTool.sketchCard,
        CanvasTool.annotate,
        CanvasTool.ellipse,
        CanvasTool.diamond,
        CanvasTool.cylinder,
        CanvasTool.parallelogram,
        CanvasTool.arrow,
        CanvasTool.text,
        CanvasTool.stickyNote,
        CanvasTool.stickyStack,
        CanvasTool.flipCard,
        CanvasTool.binder,
        CanvasTool.sticker,
        CanvasTool.document,
        CanvasTool.codeBlock,
        CanvasTool.component,
        CanvasTool.actionButton,
        CanvasTool.colorSwatch,
        CanvasTool.calendar,
        CanvasTool.kanban,
        CanvasTool.agenda,
        CanvasTool.checklist,
        CanvasTool.focusTimer,
        CanvasTool.tableGrid,
        CanvasTool.columnContainer,
        CanvasTool.todoList,
        CanvasTool.matrix2x2,
        CanvasTool.timeline,
        CanvasTool.moodboard,
        CanvasTool.nestedBoard,
        CanvasTool.mindMap,
        CanvasTool.mermaid,
        CanvasTool.aiFlowNode,
        CanvasTool.diagramShape,
        CanvasTool.chart,
        CanvasTool.mathNode,
        CanvasTool.fileCard,
        CanvasTool.mapCard,
        CanvasTool.image,
        CanvasTool.videoCard,
        CanvasTool.audioCard,
        CanvasTool.model3d,
        CanvasTool.linkCard,
        CanvasTool.embed,
        CanvasTool.poll,
        CanvasTool.alignmentScale,
        CanvasTool.spinnerWheel,
        CanvasTool.comment,
        CanvasTool.laser,
        CanvasTool.zoom,
      ],
      WorkspaceStudioMode.drawing => const <CanvasTool>[
        CanvasTool.brush,
        CanvasTool.highlight,
        CanvasTool.eraser,
        CanvasTool.laser,
        CanvasTool.drawingPaper,
        CanvasTool.sketchCard,
        CanvasTool.annotate,
        CanvasTool.frame,
        CanvasTool.rectangle,
        CanvasTool.ellipse,
        CanvasTool.arrow,
        CanvasTool.text,
        CanvasTool.colorSwatch,
        CanvasTool.image,
        CanvasTool.stickyNote,
        CanvasTool.zoom,
      ],
      WorkspaceStudioMode.motion => const <CanvasTool>[
        CanvasTool.frame,
        CanvasTool.rectangle,
        CanvasTool.ellipse,
        CanvasTool.arrow,
        CanvasTool.text,
        CanvasTool.brush,
        CanvasTool.eraser,
        CanvasTool.chart,
        CanvasTool.document,
        CanvasTool.timeline,
        CanvasTool.mindMap,
        CanvasTool.image,
        CanvasTool.videoCard,
        CanvasTool.audioCard,
        CanvasTool.model3d,
        CanvasTool.laser,
        CanvasTool.zoom,
      ],
      WorkspaceStudioMode.dev => const <CanvasTool>[
        CanvasTool.zoom,
        CanvasTool.comment,
        CanvasTool.codeBlock,
        CanvasTool.component,
        CanvasTool.frame,
        CanvasTool.rectangle,
        CanvasTool.ellipse,
        CanvasTool.diamond,
        CanvasTool.cylinder,
        CanvasTool.parallelogram,
        CanvasTool.arrow,
        CanvasTool.mermaid,
        CanvasTool.diagramShape,
        CanvasTool.mindMap,
        CanvasTool.aiFlowNode,
        CanvasTool.document,
        CanvasTool.actionButton,
        CanvasTool.tableGrid,
        CanvasTool.columnContainer,
        CanvasTool.todoList,
        CanvasTool.colorSwatch,
        CanvasTool.annotate,
        CanvasTool.linkCard,
        CanvasTool.embed,
        CanvasTool.mathNode,
        CanvasTool.text,
        CanvasTool.stickyNote,
        CanvasTool.laser,
      ],
      WorkspaceStudioMode.decks => const <CanvasTool>[
        CanvasTool.frame,
        CanvasTool.rectangle,
        CanvasTool.text,
        CanvasTool.stickyNote,
        CanvasTool.brush,
        CanvasTool.eraser,
        CanvasTool.sticker,
        CanvasTool.binder,
        CanvasTool.laser,
        CanvasTool.ellipse,
        CanvasTool.arrow,
        CanvasTool.tableGrid,
        CanvasTool.chart,
        CanvasTool.fileCard,
        CanvasTool.image,
        CanvasTool.videoCard,
        CanvasTool.audioCard,
        CanvasTool.model3d,
        CanvasTool.embed,
        CanvasTool.linkCard,
        CanvasTool.mapCard,
        CanvasTool.document,
        CanvasTool.codeBlock,
        CanvasTool.flipCard,
        CanvasTool.matrix2x2,
        CanvasTool.timeline,
        CanvasTool.mindMap,
        CanvasTool.mermaid,
        CanvasTool.poll,
        CanvasTool.alignmentScale,
        CanvasTool.spinnerWheel,
        CanvasTool.mathNode,
        CanvasTool.actionButton,
        CanvasTool.comment,
        CanvasTool.zoom,
      ],
      WorkspaceStudioMode.atelier => const <CanvasTool>[
        CanvasTool.select,
        CanvasTool.hand,
      ],
    };

    return [
      for (final tool in orderedTools)
        if (_byToolMap[tool] case final descriptor?)
          if (includeCollaboration || !descriptor.requiresCollaboration)
            descriptor,
    ];
  }

  /// Returns the descriptor for [tool], or `null` if not registered.
  static CanvasToolDescriptor? byTool(CanvasTool tool) => _byToolMap[tool];

  /// Consolidated single-category catalog displayed when browsing `+ Tools`.
  static List<CanvasToolDescriptor> compactCatalog({
    bool includeCollaboration = true,
  }) => all
      .where(
        (descriptor) =>
            descriptor.showInCompactCatalog &&
            (includeCollaboration || !descriptor.requiresCollaboration),
      )
      .toList(growable: false);

  /// Searches tools scoped to [studioMode].
  static List<CanvasToolDescriptor> searchForStudio(
    String query, {
    required WorkspaceStudioMode studioMode,
    bool includeCollaboration = true,
  }) => _rankSearch(
    query,
    studioToolsFor(studioMode, includeCollaboration: includeCollaboration),
  );

  /// Searches registered tools using case-insensitive exact, prefix, substring,
  /// and fuzzy subsequence matching across label, description, categoryTitle,
  /// shortcut, and keywords. Exact and prefix matches are ranked first.
  static List<CanvasToolDescriptor> search(
    String query, {
    bool includeCollaboration = true,
  }) {
    final eligible = all
        .where(
          (descriptor) =>
              includeCollaboration || !descriptor.requiresCollaboration,
        )
        .toList(growable: false);
    return _rankSearch(query, eligible);
  }

  static List<CanvasToolDescriptor> _rankSearch(
    String query,
    List<CanvasToolDescriptor> eligible,
  ) {
    final normalized = query.trim().toLowerCase();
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
