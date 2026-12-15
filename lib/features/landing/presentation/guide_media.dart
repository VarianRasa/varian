import 'feature_guides.dart';

/// Screenshots taken from the corresponding Varian recordings.
typedef GuideScenes = ({GuideText first, GuideText last});
const guideScenes = <String, GuideScenes>{
  'ai-panel': (
    first: (en: 'Open the AI panel', id: 'Buka panel AI'),
    last: (en: 'Review the available prompts', id: 'Lihat pilihan perintah'),
  ),
  'appearance': (
    first: (en: 'Appearance settings', id: 'Pengaturan tampilan'),
    last: (en: 'Settings menu', id: 'Menu pengaturan'),
  ),
  'asset-library-local': (
    first: (en: 'Browse the library', id: 'Jelajahi pustaka'),
    last: (en: 'Place an asset', id: 'Letakkan aset'),
  ),
  'canvas-basics': (
    first: (en: 'Frame on the board', id: 'Bingkai di papan'),
    last: (en: 'Object toolbar', id: 'Alat untuk objek'),
  ),
  'canvas-chrome': (
    first: (en: 'Name a bookmark', id: 'Beri nama penanda'),
    last: (en: 'Inspect view settings', id: 'Periksa pengaturan tampilan'),
  ),
  'canvas-search': (
    first: (en: 'Select a note', id: 'Pilih catatan'),
    last: (en: 'Find it in search', id: 'Temukan lewat pencarian'),
  ),
  'capture-inbox': (
    first: (en: 'Enter a capture', id: 'Masukkan ide'),
    last: (en: 'Review the inbox', id: 'Periksa kotak masuk'),
  ),
  'charts': (
    first: (en: 'Choose a chart', id: 'Pilih grafik'),
    last: (en: 'View the series', id: 'Lihat seri data'),
  ),
  'components': (
    first: (en: 'Select an object', id: 'Pilih objek'),
    last: (en: 'Manage components', id: 'Kelola komponen'),
  ),
  'connectors': (
    first: (en: 'Place two shapes', id: 'Letakkan dua bentuk'),
    last: (en: 'Connect the shapes', id: 'Hubungkan bentuk'),
  ),
  'document-blocks': (
    first: (en: 'Select the block', id: 'Pilih blok'),
    last: (en: 'Edit the document', id: 'Sunting dokumen'),
  ),
  'drawing-studio': (
    first: (en: 'Set up the drawing', id: 'Siapkan gambar'),
    last: (en: 'Open the drawing surface', id: 'Buka bidang gambar'),
  ),
  'embed-map': (
    first: (en: 'Add a link preview', id: 'Tambahkan pratinjau tautan'),
    last: (en: 'Place a map alongside it', id: 'Letakkan peta di sampingnya'),
  ),
  'engage-activities': (
    first: (en: 'Set up a poll', id: 'Siapkan jajak pendapat'),
    last: (en: 'Add a spinner wheel', id: 'Tambahkan roda putar'),
  ),
  'export-center': (
    first: (en: 'Select the content', id: 'Pilih konten'),
    last: (en: 'Choose an export format', id: 'Pilih format ekspor'),
  ),
  'frames-layers': (
    first: (en: 'Nest objects in a frame', id: 'Tempatkan objek dalam bingkai'),
    last: (en: 'Check the layers', id: 'Periksa lapisan'),
  ),
  'freehand-drawing': (
    first: (en: 'Draw the first stroke', id: 'Buat goresan pertama'),
    last: (en: 'Add a second path', id: 'Tambah jalur kedua'),
  ),
  'guest-save-prompt': (
    first: (en: 'Start a guest board', id: 'Mulai papan tamu'),
    last: (en: 'Select a new object', id: 'Pilih objek baru'),
  ),
  'history-undo': (
    first: (en: 'Object on the board', id: 'Objek di papan'),
    last: (en: 'Board after undo', id: 'Papan setelah pembatalan'),
  ),
  'import-dialog': (
    first: (en: 'Review the source', id: 'Periksa sumber'),
    last: (en: 'See the imported diagram', id: 'Lihat diagram hasil impor'),
  ),
  'inspect-handoff': (
    first: (en: 'Select the design', id: 'Pilih desain'),
    last: (en: 'Inspect its properties', id: 'Periksa propertinya'),
  ),
  'language-switch': (
    first: (en: 'Open the project library', id: 'Buka pustaka proyek'),
    last: (en: 'Check interface labels', id: 'Periksa label antarmuka'),
  ),
  'math-swatches': (
    first: (en: 'Edit the expression', id: 'Sunting ekspresi'),
    last: (en: 'Choose a swatch', id: 'Pilih sampel warna'),
  ),
  'media-cards': (
    first: (en: 'Start on the canvas', id: 'Mulai di kanvas'),
    last: (en: 'Select the media card', id: 'Pilih kartu media'),
  ),
  'mermaid': (
    first: (en: 'Edit diagram text', id: 'Sunting teks diagram'),
    last: (en: 'Check the rendered nodes', id: 'Periksa simpul diagram'),
  ),
  'model3d': (
    first: (en: 'Find the 3D tool', id: 'Temukan alat 3D'),
    last: (en: 'Inspect the model frame', id: 'Periksa bingkai model'),
  ),
  'notes-graph': (
    first: (en: 'Browse notes', id: 'Jelajahi catatan'),
    last: (en: 'Inspect the graph view', id: 'Periksa tampilan graf'),
  ),
  'notes-templates-trash': (
    first: (en: 'Browse the notebook', id: 'Jelajahi buku catatan'),
    last: (en: 'Review the dialog', id: 'Periksa dialog'),
  ),
  'notes-writing': (
    first: (en: 'Open a note', id: 'Buka catatan'),
    last: (en: 'Edit the note', id: 'Sunting catatan'),
  ),
  'onboarding-dialog': (
    first: (en: 'Name a local project', id: 'Beri nama proyek lokal'),
    last: (
      en: 'Find the project in the library',
      id: 'Temukan proyek di pustaka',
    ),
  ),
  'pdf-viewer': (
    first: (en: 'Place a PDF card', id: 'Letakkan kartu PDF'),
    last: (en: 'Read the PDF', id: 'Baca PDF'),
  ),
  'planning-nodes': (
    first: (en: 'Set up the board', id: 'Siapkan papan'),
    last: (en: 'Review the planning table', id: 'Periksa tabel rencana'),
  ),
  'present-mode': (
    first: (en: 'Arrange frames', id: 'Susun bingkai'),
    last: (en: 'Focus on one slide', id: 'Fokus pada satu slide'),
  ),
  'project-library': (
    first: (en: 'Create a project', id: 'Buat proyek'),
    last: (en: 'Browse projects', id: 'Jelajahi proyek'),
  ),
  'project-templates': (
    first: (en: 'Start a new project', id: 'Mulai proyek baru'),
    last: (en: 'Choose a template', id: 'Pilih templat'),
  ),
  'quick-capture': (
    first: (en: 'Search for a command', id: 'Cari perintah'),
    last: (en: 'Apply it to the board', id: 'Terapkan di papan'),
  ),
  'sign-in-form': (
    first: (en: 'Account fields', id: 'Kolom akun'),
    last: (en: 'Sign-in options', id: 'Pilihan masuk'),
  ),
};

/// A guide without its own recording always identifies the example by name.
const _examples = {
  'mind-map': 'connectors',
  'audio-video': 'media-cards',
  'collaboration': 'sign-in-form',
  'meetings': 'present-mode',
  'review': 'inspect-handoff',
  'publishing': 'export-center',
  'governance': 'project-library',
};

const _related = <String, List<String>>{
  'ai-panel': ['quick-capture', 'notes-writing'],
  'appearance': ['language-switch', 'canvas-chrome'],
  'asset-library-local': ['components', 'import-dialog'],
  'canvas-basics': ['frames-layers', 'connectors'],
  'canvas-chrome': ['frames-layers', 'canvas-search'],
  'canvas-search': ['quick-capture', 'canvas-chrome'],
  'capture-inbox': ['notes-writing', 'notes-graph'],
  'charts': ['planning-nodes', 'engage-activities'],
  'components': ['asset-library-local', 'frames-layers'],
  'connectors': ['mermaid', 'frames-layers'],
  'document-blocks': ['notes-writing', 'pdf-viewer'],
  'drawing-studio': ['freehand-drawing', 'math-swatches'],
  'embed-map': ['media-cards', 'pdf-viewer'],
  'engage-activities': ['charts', 'present-mode'],
  'export-center': ['inspect-handoff', 'present-mode'],
  'frames-layers': ['canvas-chrome', 'present-mode'],
  'freehand-drawing': ['drawing-studio', 'history-undo'],
  'guest-save-prompt': ['sign-in-form', 'export-center'],
  'history-undo': ['freehand-drawing', 'connectors'],
  'import-dialog': ['mermaid', 'export-center'],
  'inspect-handoff': ['export-center', 'components'],
  'language-switch': ['appearance', 'project-library'],
  'math-swatches': ['drawing-studio', 'charts'],
  'media-cards': ['embed-map', 'asset-library-local'],
  'mermaid': ['connectors', 'import-dialog'],
  'model3d': ['media-cards', 'import-dialog'],
  'notes-graph': ['notes-writing', 'notes-templates-trash'],
  'notes-templates-trash': ['notes-writing', 'notes-graph'],
  'notes-writing': ['capture-inbox', 'document-blocks'],
  'onboarding-dialog': ['project-library', 'project-templates'],
  'pdf-viewer': ['document-blocks', 'media-cards'],
  'planning-nodes': ['charts', 'frames-layers'],
  'present-mode': ['frames-layers', 'export-center'],
  'project-library': ['project-templates', 'onboarding-dialog'],
  'project-templates': ['onboarding-dialog', 'frames-layers'],
  'quick-capture': ['canvas-search', 'charts'],
  'sign-in-form': ['guest-save-prompt', 'project-library'],
  'mind-map': ['mermaid', 'notes-graph'],
  'audio-video': ['embed-map', 'present-mode'],
  'collaboration': ['project-library', 'guest-save-prompt'],
  'meetings': ['sign-in-form', 'canvas-chrome'],
  'review': ['canvas-chrome', 'export-center'],
  'publishing': ['present-mode', 'project-library'],
  'governance': ['sign-in-form', 'inspect-handoff'],
};

extension GuideMedia on FeatureGuide {
  FeatureGuide get recording => hasVideo ? this : _bySlug(_examples[slug]!);
  Iterable<FeatureGuide> get related => _related[slug]!.map(_bySlug);
}

FeatureGuide _bySlug(String slug) =>
    featureGuides.firstWhere((g) => g.slug == slug);
