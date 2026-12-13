/// Shared by the tour, the feature index and public documentation.
typedef GuideText = ({String en, String id});

extension GuideTranslation on GuideText {
  String localize(bool indonesian) => indonesian ? id : en;
}

class FeatureGuide {
  const FeatureGuide(
    this.slug,
    this.title,
    this.summary,
    this.instructions, {
    this.hasVideo = true,
  });

  final String slug;
  final GuideText title;
  final GuideText summary;
  final GuideText instructions;
  final bool hasVideo;

  bool matches(String query) {
    final needle = query.trim().toLowerCase();
    return [
      slug,
      title.en,
      title.id,
      summary.en,
      summary.id,
      instructions.en,
      instructions.id,
    ].any((value) => value.toLowerCase().contains(needle));
  }
}

final guideSections = <GuideText, List<FeatureGuide>>{
  (en: 'Start here', id: 'Mulai di sini'): const [
    FeatureGuide(
      'canvas-basics',
      (en: 'Your first canvas', id: 'Kanvas pertama'),
      (
        en: 'Plan a launch on one board. Start with a sticky note for the goal and add a shape for the first task.',
        id: 'Rencanakan peluncuran di satu papan. Tulis tujuan pada catatan tempel dan buat bentuk untuk tugas pertama.',
      ),
      (
        en: 'Choose the sticky note tool and click an empty spot. Type the goal, then drag the note beside the task. Select either object to change its color.',
        id: 'Pilih alat catatan tempel dan klik area kosong. Ketik tujuan, lalu seret catatan di samping tugas. Pilih objek untuk mengubah warnanya.',
      ),
    ),
    FeatureGuide(
      'guest-save-prompt',
      (en: 'Guest drafts', id: 'Draf tamu'),
      (
        en: 'Start creating opens the guest canvas. The demo on the landing page is a separate practice board.',
        id: 'Mulai membuat membuka kanvas tamu. Demo di halaman depan adalah papan latihan terpisah.',
      ),
      (
        en: 'Work in the same browser profile to keep your local draft. Use the save prompt to sign in when you need an account. Export a copy before clearing browser data.',
        id: 'Gunakan profil peramban yang sama untuk mengakses draf lokal. Masuk dari dialog penyimpanan saat membutuhkan akun. Ekspor salinan sebelum menghapus data peramban.',
      ),
    ),
    FeatureGuide(
      'sign-in-form',
      (en: 'Your account', id: 'Akun Anda'),
      (
        en: 'Sign in to use shared rooms or access projects associated with your account.',
        id: 'Masuk untuk menggunakan ruang bersama atau mengakses proyek yang terhubung dengan akun Anda.',
      ),
      (
        en: 'Open Sign in. For a new account, choose Sign up and confirm your email if prompted. Return to the app and sign in with the same address.',
        id: 'Buka Masuk. Untuk akun baru, pilih Daftar dan konfirmasikan email jika diminta. Kembali ke aplikasi dan masuk dengan alamat yang sama.',
      ),
    ),
    FeatureGuide(
      'onboarding-dialog',
      (en: 'Local projects', id: 'Proyek lokal'),
      (
        en: 'Create an editable project on this device even when the cloud is unavailable.',
        id: 'Buat proyek yang bisa diedit di perangkat ini saat layanan cloud tidak tersedia.',
      ),
      (
        en: 'Open the project library and create a project. Choose a blank board for a free-form sketch, or pick a template for a structured plan.',
        id: 'Buka pustaka proyek dan buat proyek. Pilih papan kosong untuk sketsa bebas atau gunakan templat untuk rencana terstruktur.',
      ),
    ),
    FeatureGuide(
      'project-library',
      (en: 'Project library', id: 'Pustaka proyek'),
      (
        en: 'Find a board by name or separate finished work from active work.',
        id: 'Temukan papan berdasarkan nama atau pisahkan pekerjaan yang sudah selesai dari proyek aktif.',
      ),
      (
        en: 'Search for the project title. Check the Active, Archived and Trash filters if a board is missing. Restore a trashed project before editing it.',
        id: 'Cari judul proyek. Periksa filter Aktif, Arsip, dan Sampah jika papan tidak terlihat. Pulihkan proyek dari Sampah sebelum mengeditnya.',
      ),
    ),
    FeatureGuide(
      'project-templates',
      (en: 'Templates', id: 'Templat'),
      (
        en: 'A template gives a new board a starting structure.',
        id: 'Templat memberi struktur awal untuk papan baru.',
      ),
      (
        en: 'In the new project dialog, choose a template and name the project. Replace example labels with your own milestones and move the frames into order.',
        id: 'Di dialog proyek baru, pilih templat dan beri nama proyek. Ganti contoh label dengan target Anda dan urutkan bingkai.',
      ),
    ),
  ],
  (en: 'Canvas tools', id: 'Alat kanvas'): const [
    FeatureGuide(
      'quick-capture',
      (en: 'Command palette', id: 'Palet perintah'),
      (
        en: 'Find an action from the keyboard without opening each toolbar menu.',
        id: 'Cari tindakan dari papan ketik tanpa membuka tiap menu alat.',
      ),
      (
        en: 'Focus the canvas and press Ctrl+K. Type part of an action name, then select a result. Some actions need a selection first.',
        id: 'Fokuskan kanvas lalu tekan Ctrl+K. Ketik sebagian nama tindakan dan pilih hasilnya. Beberapa tindakan memerlukan objek terpilih.',
      ),
    ),
    FeatureGuide(
      'canvas-search',
      (en: 'Find objects', id: 'Cari objek'),
      (
        en: 'Jump to a phrase on a large board.',
        id: 'Temukan frasa di papan besar.',
      ),
      (
        en: 'Open canvas search and type a word from a note. Select a match to move the view to its location. Use a more specific phrase to narrow the list.',
        id: 'Buka pencarian kanvas dan ketik kata dari catatan. Pilih hasil untuk berpindah ke lokasinya. Gunakan frasa yang lebih spesifik untuk mempersempit hasil.',
      ),
    ),
    FeatureGuide(
      'canvas-chrome',
      (en: 'Bookmarks and grid', id: 'Markah dan kisi'),
      (
        en: 'Save a camera position so you can return to a detail during a review.',
        id: 'Simpan posisi tampilan untuk kembali ke detail saat peninjauan.',
      ),
      (
        en: 'Pan and zoom to a frame, then name a viewport bookmark. Turn on the grid and rulers in precision settings to align nearby objects. Reopen the bookmark to restore the view.',
        id: 'Geser dan perbesar tampilan ke bingkai, lalu beri nama markah tampilan. Aktifkan kisi dan penggaris di pengaturan presisi untuk menyelaraskan objek. Buka markah untuk kembali ke tampilan tadi.',
      ),
    ),
    FeatureGuide(
      'frames-layers',
      (en: 'Frames and layers', id: 'Bingkai dan lapisan'),
      (
        en: 'Group related work in a frame and manage overlap in Layers.',
        id: 'Kelompokkan objek terkait dalam bingkai dan atur tumpang tindih di panel Lapisan.',
      ),
      (
        en: 'Draw a frame around a design and give it a name. Add a smaller frame inside it for a detail view. Open Layers to check nesting and reorder overlapping objects.',
        id: 'Buat bingkai di sekitar desain dan beri nama. Tambahkan bingkai kecil di dalamnya untuk tampilan detail. Buka Lapisan untuk memeriksa hierarki dan mengurutkan objek.',
      ),
    ),
    FeatureGuide(
      'connectors',
      (en: 'Shapes and connectors', id: 'Bentuk dan penghubung'),
      (
        en: 'Turn a set of notes into a flowchart. Use a diamond for a decision and rectangles for actions.',
        id: 'Ubah catatan menjadi diagram alur. Gunakan belah ketupat untuk keputusan dan persegi panjang untuk tindakan.',
      ),
      (
        en: 'Place two shapes, select a connector and drag from an anchor on the first to the second. Move one shape to check that the connector follows.',
        id: 'Letakkan dua bentuk, pilih penghubung lalu seret dari titik tambat bentuk pertama ke bentuk kedua. Geser salah satu bentuk untuk memeriksa sambungannya.',
      ),
    ),
    FeatureGuide(
      'history-undo',
      (en: 'Undo and redo', id: 'Urungkan dan ulangi'),
      (
        en: 'Try a different layout and step back through your edits.',
        id: 'Coba tata letak baru dan telusuri kembali perubahan Anda.',
      ),
      (
        en: 'Move an object, then use Undo to return it to its earlier position. Use Redo before making a new edit to compare the two layouts.',
        id: 'Pindahkan objek, lalu pilih Urungkan untuk mengembalikan posisinya. Pilih Ulangi sebelum mengedit lagi untuk membandingkan tata letak.',
      ),
    ),
  ],
  (en: 'Drawing and design', id: 'Gambar dan desain'): const [
    FeatureGuide(
      'freehand-drawing',
      (en: 'Sketches and paths', id: 'Sketsa dan jalur'),
      (
        en: 'Sketch over a reference or draw a precise vector outline.',
        id: 'Buat sketsa di atas referensi atau gambar garis vektor yang presisi.',
      ),
      (
        en: 'Choose a freehand brush and drag to draw a stroke. For a clean outline, place points with the pen tool and adjust the path handles to shape curves.',
        id: 'Pilih kuas bebas dan seret untuk membuat goresan. Untuk garis presisi, tempatkan titik dengan pena lalu geser gagang jalur untuk membentuk kurva.',
      ),
    ),
    FeatureGuide(
      'drawing-studio',
      (en: 'Drawing Paper Studio', id: 'Studio Kertas Gambar'),
      (
        en: 'Keep a detailed illustration on its own sheet inside the board.',
        id: 'Kerjakan ilustrasi detail pada lembar tersendiri di dalam papan.',
      ),
      (
        en: 'Add Drawing Paper and open its studio. Set brush size and opacity. Increase stabilization for smoother strokes, then return to the board to position the sheet.',
        id: 'Tambahkan Kertas Gambar dan buka studionya. Atur ukuran dan opasitas kuas. Tingkatkan stabilisasi untuk memperhalus goresan lalu kembali ke papan untuk menata lembar.',
      ),
    ),
    FeatureGuide(
      'components',
      (en: 'Reusable components', id: 'Komponen pakai ulang'),
      (
        en: 'Keep repeating elements such as buttons tied to one master.',
        id: 'Hubungkan elemen berulang seperti tombol ke satu komponen utama.',
      ),
      (
        en: 'Press K on the canvas to place a master. Publish the component and insert instances from the Component Library. Check an instance after changing the master.',
        id: 'Tekan K di kanvas untuk menempatkan komponen utama. Terbitkan komponen dan sisipkan salinannya dari Pustaka Komponen. Periksa salinan setelah mengubah komponen utama.',
      ),
    ),
    FeatureGuide(
      'math-swatches',
      (en: 'Formulas and colors', id: 'Rumus dan warna'),
      (
        en: 'Keep equations or color samples next to the design they describe.',
        id: 'Letakkan persamaan atau sampel warna di samping desain terkait.',
      ),
      (
        en: 'Add a math object and enter a formula. For a color reference, insert a swatch and set its value to the project color.',
        id: 'Tambahkan objek matematika dan masukkan rumus. Untuk referensi warna, sisipkan sampel dan atur nilainya sesuai warna proyek.',
      ),
    ),
    FeatureGuide(
      'asset-library-local',
      (en: 'Asset library', id: 'Pustaka aset'),
      (
        en: 'Use built-in graphics to illustrate a board.',
        id: 'Gunakan grafis bawaan untuk mengilustrasikan papan.',
      ),
      (
        en: 'Open the asset library and choose a local graphic to insert it. Resize it beside the content. Online collections depend on a configured service.',
        id: 'Buka pustaka aset dan pilih grafis lokal untuk menyisipkannya. Sesuaikan ukurannya di samping konten. Koleksi daring memerlukan layanan yang dikonfigurasi.',
      ),
    ),
  ],
  (en: 'Diagrams and planning', id: 'Diagram dan perencanaan'): const [
    FeatureGuide(
      'mermaid',
      (en: 'Mermaid diagrams', id: 'Diagram Mermaid'),
      (
        en: 'Convert a text description into a diagram you can revise.',
        id: 'Ubah deskripsi teks menjadi diagram yang bisa diperbarui.',
      ),
      (
        en: 'Insert a Mermaid block. Try “graph LR” on the first line and “A[Draft] --> B[Review]” on the next. Change a label and check the preview.',
        id: 'Sisipkan blok Mermaid. Coba “graph LR” di baris pertama dan “A[Draf] --> B[Tinjau]” di baris berikutnya. Ubah label dan periksa pratinjau.',
      ),
    ),
    FeatureGuide(
      'mind-map',
      (en: 'Mind maps', id: 'Peta pikiran'),
      (
        en: 'Explore several directions from one central idea.',
        id: 'Jelajahi beberapa kemungkinan dari satu ide utama.',
      ),
      (
        en: 'Create a mind map with the project name at its center. Add a branch for each audience, then break each branch into smaller needs.',
        id: 'Buat peta pikiran dengan nama proyek di tengah. Tambahkan cabang untuk tiap kelompok pengguna, lalu uraikan kebutuhan mereka di setiap cabang.',
      ),
      hasVideo: false,
    ),
    FeatureGuide(
      'charts',
      (en: 'Charts', id: 'Grafik'),
      (
        en: 'Compare values without leaving the board.',
        id: 'Bandingkan nilai tanpa meninggalkan papan.',
      ),
      (
        en: 'Add a chart and open its data editor. Enter one label and value for each category. Check the plotted values after editing a row.',
        id: 'Tambahkan grafik lalu buka editor datanya. Masukkan label dan nilai untuk setiap kategori. Periksa hasil grafik setelah mengedit baris.',
      ),
    ),
    FeatureGuide(
      'planning-nodes',
      (en: 'Tasks and tables', id: 'Tugas dan tabel'),
      (
        en: 'Track work alongside your sketches and decisions.',
        id: 'Pantau pekerjaan di samping sketsa dan keputusan.',
      ),
      (
        en: 'Insert a to-do list to check off tasks. Use a table for owners and dates, a timeline for milestones and a 2×2 matrix to compare impact and effort.',
        id: 'Sisipkan daftar tugas untuk menandai pekerjaan selesai. Gunakan tabel untuk penanggung jawab dan tanggal, linimasa untuk target, serta matriks 2×2 untuk membandingkan dampak dan usaha.',
      ),
    ),
    FeatureGuide(
      'engage-activities',
      (en: 'Polls and activities', id: 'Jajak pendapat dan aktivitas'),
      (
        en: 'Turn a workshop question into an activity on the board.',
        id: 'Ubah pertanyaan lokakarya menjadi aktivitas di papan.',
      ),
      (
        en: 'Insert a poll and add a choice for each proposal. Use an alignment scale to rate agreement or put names on a spinner wheel to choose a presenter.',
        id: 'Sisipkan jajak pendapat dan tambahkan pilihan untuk setiap usulan. Gunakan skala persetujuan untuk menilai kesepakatan atau isi roda putar dengan nama calon penyaji.',
      ),
    ),
  ],
  (en: 'Notes and documents', id: 'Catatan dan dokumen'): const [
    FeatureGuide(
      'capture-inbox',
      (en: 'Capture Inbox', id: 'Kotak tangkapan'),
      (
        en: 'Collect text, links, images, audio and files locally before deciding where they belong.',
        id: 'Kumpulkan teks, tautan, gambar, audio, dan berkas secara lokal sebelum menentukan tempatnya.',
      ),
      (
        en: 'Open Capture Inbox, select an item and choose Add to canvas. Choose an active local project with edit access. The copy on the board stays independent of the original.',
        id: 'Buka Kotak tangkapan, pilih item lalu pilih Tambahkan ke kanvas. Pilih proyek lokal aktif yang bisa Anda edit. Salinan di papan terpisah dari item asli.',
      ),
    ),
    FeatureGuide(
      'notes-writing',
      (en: 'Private Markdown notes', id: 'Catatan Markdown pribadi'),
      (
        en: 'Write longer ideas in the local notes library. Notes stay on this device.',
        id: 'Tuliskan ide panjang di pustaka catatan lokal. Catatan tetap berada di perangkat ini.',
      ),
      (
        en: 'Create a page in Notes. Add a heading, write your text in Markdown and link related pages with double brackets. Use the notes canvas to arrange related material visually.',
        id: 'Buat halaman di Catatan. Tambahkan judul, tulis teks dalam Markdown, dan tautkan halaman terkait dengan kurung siku ganda. Gunakan kanvas catatan untuk menata materi secara visual.',
      ),
    ),
    FeatureGuide(
      'notes-graph',
      (en: 'Knowledge graph', id: 'Graf pengetahuan'),
      (
        en: 'See which notes share ideas through links and backlinks.',
        id: 'Lihat hubungan antarcatatan melalui tautan dan tautan balik.',
      ),
      (
        en: 'Type [[Research]] inside another note and link it to the Research page. Open Graph, then filter by note or tag to follow connections.',
        id: 'Ketik [[Riset]] di catatan lain dan hubungkan ke halaman Riset. Buka Graf, lalu saring menurut catatan atau tag untuk menelusuri hubungan.',
      ),
    ),
    FeatureGuide(
      'notes-templates-trash',
      (en: 'Note templates and trash', id: 'Templat dan sampah catatan'),
      (
        en: 'Reuse a meeting outline and recover notes deleted by mistake.',
        id: 'Gunakan kembali kerangka rapat dan pulihkan catatan yang terhapus.',
      ),
      (
        en: 'In Templates, create a Markdown outline with {{date}} for the meeting date. Apply it to a new note. To recover a deleted page, open Trash and restore it.',
        id: 'Di Templat, buat kerangka Markdown dengan {{date}} untuk tanggal rapat. Terapkan pada catatan baru. Untuk memulihkan halaman yang terhapus, buka Sampah dan pilih Pulihkan.',
      ),
    ),
    FeatureGuide(
      'document-blocks',
      (en: 'Documents and code', id: 'Dokumen dan kode'),
      (
        en: 'Keep a brief beside its sketches and implementation notes.',
        id: 'Simpan ringkasan proyek di samping sketsa dan catatan implementasi.',
      ),
      (
        en: 'Insert a document block and open the full editor to write the brief. Add a code block beside it to display an example without running it.',
        id: 'Sisipkan blok dokumen dan buka editor lengkap untuk menulis ringkasan. Tambahkan blok kode di sampingnya untuk menampilkan contoh tanpa menjalankannya.',
      ),
    ),
  ],
  (en: 'Media and 3D', id: 'Media dan 3D'): const [
    FeatureGuide(
      'media-cards',
      (en: 'Images and files', id: 'Gambar dan berkas'),
      (
        en: 'Build a reference board from images and attached files.',
        id: 'Susun papan referensi dari gambar dan lampiran.',
      ),
      (
        en: 'Drop an image on the canvas. Resize the card and crop it to the detail you need. Attach a source file beside the crop to keep the original within reach.',
        id: 'Taruh gambar di kanvas. Ubah ukuran kartu dan potong ke bagian yang dibutuhkan. Lampirkan berkas sumber di samping potongan agar mudah diakses.',
      ),
    ),
    FeatureGuide(
      'pdf-viewer',
      (en: 'PDF reader', id: 'Pembaca PDF'),
      (
        en: 'Read a specification alongside the design.',
        id: 'Baca spesifikasi di samping desain.',
      ),
      (
        en: 'Attach a PDF to the board. Browse the document in the card and open the full viewer for a closer look. Put a note beside the relevant page reference.',
        id: 'Lampirkan PDF ke papan. Telusuri dokumen dalam kartu dan buka penampil lengkap untuk membaca detail. Tambahkan catatan di samping rujukan halaman terkait.',
      ),
    ),
    FeatureGuide(
      'embed-map',
      (en: 'Links, embeds and maps', id: 'Tautan, sematan, dan peta'),
      (
        en: 'Place a location or a web reference in context.',
        id: 'Letakkan lokasi atau referensi web sesuai konteksnya.',
      ),
      (
        en: 'Paste a URL into a link card or choose an embed for a supported site. For a location, add a map, set its position and zoom in. Some sites block embedded views.',
        id: 'Tempel URL ke kartu tautan atau pilih sematan untuk situs yang didukung. Untuk lokasi, tambahkan peta, atur posisi dan perbesar. Sebagian situs memblokir sematan.',
      ),
    ),
    FeatureGuide(
      'audio-video',
      (en: 'Audio and video', id: 'Audio dan video'),
      (
        en: 'Keep a recording next to storyboard frames.',
        id: 'Simpan rekaman di samping bingkai papan cerita.',
      ),
      (
        en: 'Insert an audio or video card, choose a supported source and check playback. Keep linked files available when sharing a project with others.',
        id: 'Sisipkan kartu audio atau video, pilih sumber yang didukung lalu periksa pemutaran. Pastikan berkas tertaut tetap tersedia saat berbagi proyek.',
      ),
      hasVideo: false,
    ),
    FeatureGuide(
      'model3d',
      (en: '3D models and GLB', id: 'Model 3D dan GLB'),
      (
        en: 'Inspect a model from several angles on the board or in 3D Studio. Import a .glb file up to 100 MB.',
        id: 'Periksa model dari beberapa sudut di papan atau di Studio 3D. Impor berkas .glb hingga 100 MB.',
      ),
      (
        en: 'Choose Media & Cards → 3D Model (GLB) or drop a file onto the board. Select the model, drag to orbit, scroll to zoom and Shift-drag to pan. Drag the header to move the card. Use the inspector to check wireframe, materials and UVs.',
        id: 'Pilih Media & Cards → 3D Model (GLB) atau taruh berkas di papan. Pilih model. Putar dengan menyeret, perbesar dengan menggulir, dan tahan Shift saat menyeret untuk menggeser. Seret judul untuk memindahkan kartu. Periksa kerangka, material, dan UV di inspektur.',
      ),
    ),
  ],
  (en: 'Working together', id: 'Bekerja bersama'): const [
    FeatureGuide(
      'collaboration',
      (en: 'Collaboration rooms', id: 'Ruang kolaborasi'),
      (
        en: 'Edit a shared board with signed-in teammates. A room uses a six-digit ID and expires after the lifetime chosen by the host.',
        id: 'Edit papan bersama rekan yang sudah masuk. Ruang menggunakan ID enam digit dan berakhir sesuai durasi yang ditentukan pembuatnya.',
      ),
      (
        en: 'Open Collaboration Room, choose the duration and share the ID with teammates. They enter it in Join Room. In Members, the host can grant editing, commenting or viewing access and revoke access later.',
        id: 'Buka Ruang Kolaborasi, pilih durasi lalu bagikan ID kepada tim. Mereka memasukkannya di Gabung Ruang. Di Anggota, pembuat ruang dapat memberi hak mengedit, berkomentar, atau melihat, lalu mencabutnya.',
      ),
      hasVideo: false,
    ),
    FeatureGuide(
      'meetings',
      (en: 'Meetings and following', id: 'Rapat dan mengikuti tampilan'),
      (
        en: 'Project members can meet when the meeting service is configured. Use Chrome or Windows with a signed-in project account.',
        id: 'Anggota proyek bisa rapat jika layanan rapat sudah dikonfigurasi. Gunakan Chrome atau Windows dengan akun anggota proyek.',
      ),
      (
        en: 'Join the project meeting and check your microphone and camera. In a collaboration room, request Follow viewport to see a teammate’s canvas view. Sharing a screen requires separate consent.',
        id: 'Gabung ke rapat proyek dan periksa mikrofon serta kamera. Di ruang kolaborasi, minta izin mengikuti tampilan kanvas rekan. Berbagi layar memerlukan persetujuan terpisah.',
      ),
      hasVideo: false,
    ),
    FeatureGuide(
      'review',
      (en: 'Review workflow', id: 'Alur peninjauan'),
      (
        en: 'Direct reviewers to a specific object and track what needs approval.',
        id: 'Arahkan peninjau ke objek tertentu dan lacak bagian yang perlu disetujui.',
      ),
      (
        en: 'In Review & Handoff, select the object for Spotlight. Add checklist items for outstanding changes and create walkthrough steps for reviewers. Check the approval status before handoff.',
        id: 'Di Review & Handoff, pilih objek untuk Spotlight. Tambahkan daftar periksa untuk perubahan yang tersisa dan buat langkah panduan bagi peninjau. Periksa status persetujuan sebelum serah terima.',
      ),
      hasVideo: false,
    ),
    FeatureGuide(
      'present-mode',
      (en: 'Presentations', id: 'Presentasi'),
      (
        en: 'Turn frames into a guided presentation directly from the board.',
        id: 'Jadikan rangkaian bingkai sebagai presentasi langsung dari papan.',
      ),
      (
        en: 'Arrange the content in named frames. Enter Present mode and step through the frames. Check the order and text size before presenting to an audience.',
        id: 'Susun konten dalam bingkai bernama. Buka mode Presentasi dan telusuri tiap bingkai. Periksa urutan dan ukuran teks sebelum menyajikannya.',
      ),
    ),
    FeatureGuide(
      'publishing',
      (en: 'Publish a snapshot', id: 'Terbitkan cuplikan'),
      (
        en: 'Share a specific version of a project. Later edits stay separate from the snapshot.',
        id: 'Bagikan versi tertentu dari proyek. Perubahan berikutnya tetap terpisah dari cuplikan.',
      ),
      (
        en: 'With sharing enabled and the required access, open the publishing controls. Review the content and download permissions before publishing a link. Publish a new snapshot when you want to share changes.',
        id: 'Jika berbagi diizinkan dan Anda memiliki akses, buka pengaturan publikasi. Periksa konten dan izin unduhan sebelum menerbitkan tautan. Terbitkan cuplikan baru untuk membagikan perubahan.',
      ),
      hasVideo: false,
    ),
  ],
  (en: 'Files and handoff', id: 'Berkas dan serah terima'): const [
    FeatureGuide(
      'import-dialog',
      (en: 'Import documents', id: 'Impor dokumen'),
      (
        en: 'Import Mermaid, PDF or PPTX material as a starting point for a board.',
        id: 'Impor materi Mermaid, PDF, atau PPTX untuk memulai papan.',
      ),
      (
        en: 'Choose Import, provide the file or Mermaid source, then review the preview and any conversion warnings. Keep the original for details such as animations and exact typography that may not transfer.',
        id: 'Pilih Impor, masukkan berkas atau kode Mermaid lalu periksa pratinjau dan peringatan konversi. Simpan berkas asli untuk detail seperti animasi dan tipografi yang mungkin berubah.',
      ),
    ),
    FeatureGuide(
      'inspect-handoff',
      (en: 'Inspect and hand off', id: 'Inspeksi dan serah terima'),
      (
        en: 'Translate a design selection into a reference for implementation.',
        id: 'Ubah pilihan desain menjadi acuan implementasi.',
      ),
      (
        en: 'Select an object, open Inspect and check its dimensions and styles. Choose CSS, Flutter, SVG or JSON for the handoff. Review the result in the target project.',
        id: 'Pilih objek, buka Inspeksi lalu periksa dimensi dan gayanya. Pilih CSS, Flutter, SVG, atau JSON untuk serah terima. Periksa hasilnya di proyek tujuan.',
      ),
    ),
    FeatureGuide(
      'export-center',
      (en: 'Export center', id: 'Pusat ekspor'),
      (
        en: 'Save a picture of the work or keep structured canvas data.',
        id: 'Simpan gambar hasil kerja atau pertahankan struktur data kanvas.',
      ),
      (
        en: 'Choose the full canvas, a selection or a frame in Export. Use PNG for an image, SVG for vector output or JSON for canvas data. Check the preview and keep source media with the project.',
        id: 'Pilih seluruh kanvas, objek terpilih, atau bingkai di Ekspor. Gunakan PNG untuk gambar, SVG untuk vektor, atau JSON untuk data kanvas. Periksa pratinjau dan simpan media sumber bersama proyek.',
      ),
    ),
  ],
  (en: 'Settings and AI', id: 'Pengaturan dan AI'): const [
    FeatureGuide(
      'appearance',
      (en: 'Appearance', id: 'Tampilan'),
      (
        en: 'Adjust the workspace for your screen.',
        id: 'Sesuaikan ruang kerja dengan layar Anda.',
      ),
      (
        en: 'Open Settings → Appearance and choose a palette. Adjust corner radius and interface scale, then check that the inspector and toolbar fit on your screen.',
        id: 'Buka Pengaturan → Tampilan dan pilih palet. Sesuaikan radius sudut dan skala antarmuka lalu periksa apakah inspektur dan bilah alat muat di layar.',
      ),
    ),
    FeatureGuide(
      'language-switch',
      (en: 'Language and accessibility', id: 'Bahasa dan aksesibilitas'),
      (
        en: 'The landing page and guides follow the app language. Reduced motion keeps the tour still until you interact.',
        id: 'Halaman depan dan panduan mengikuti bahasa aplikasi. Mode kurangi gerak menahan animasi tur hingga Anda berinteraksi.',
      ),
      (
        en: 'Change the language between English and Bahasa Indonesia. In accessibility settings, try larger text, higher contrast or reduced motion. Reopen a guide to check the result.',
        id: 'Ganti bahasa antara Inggris dan Bahasa Indonesia. Di pengaturan aksesibilitas, coba teks lebih besar, kontras tinggi, atau kurangi gerak. Buka panduan untuk melihat hasilnya.',
      ),
    ),
    FeatureGuide(
      'ai-panel',
      (en: 'AI tools and agent', id: 'Alat dan agen AI'),
      (
        en: 'The AI panel needs a compatible provider. Available actions depend on your model, workspace policy and edit permissions.',
        id: 'Panel AI memerlukan penyedia yang kompatibel. Tindakan yang tersedia bergantung pada model, kebijakan ruang kerja, dan izin edit.',
      ),
      (
        en: 'Choose Create for a generation task or Agent to work with canvas objects. Attach an image for image editing or video. Use Ask to review proposed changes or Read-only for inspection. 3D generation requires a separate worker.',
        id: 'Pilih Create untuk membuat konten atau Agent untuk mengolah objek kanvas. Lampirkan gambar untuk penyuntingan gambar atau video. Gunakan Ask untuk meninjau usulan perubahan atau Read-only untuk inspeksi. Pembuatan 3D memerlukan layanan pekerja terpisah.',
      ),
    ),
    FeatureGuide(
      'governance',
      (en: 'Workspace policies', id: 'Kebijakan ruang kerja'),
      (
        en: 'Workspace rules can limit public sharing, embeds, AI generation and data export.',
        id: 'Aturan ruang kerja bisa membatasi berbagi publik, sematan, pembuatan konten AI, dan ekspor data.',
      ),
      (
        en: 'Check Workspace Governance for policy status, available plugins and recent audit activity. If an action is restricted, contact someone who manages the workspace.',
        id: 'Periksa Workspace Governance untuk status kebijakan, plugin yang tersedia, dan aktivitas audit terbaru. Jika tindakan dibatasi, hubungi pengelola ruang kerja.',
      ),
      hasVideo: false,
    ),
  ],
};

final featureGuides = guideSections.values
    .expand((guides) => guides)
    .toList(growable: false);
