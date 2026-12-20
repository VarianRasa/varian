# R0 · Cakupan rilis pertama Varian

19 Desember 2026 · Basis kode `f66cafb3` beserta perubahan lokal R0 · [Roadmap](varian-roadmap.md)

**R0 selesai untuk penetapan cakupan.** Ketiga platform sudah disetujui, setiap alur wajib memiliki skenario uji, dan risiko kritis ditugaskan ke peran terkait. R1 dimulai dengan verifikasi perangkat dan ketahanan data. Status ini tidak menyatakan aplikasi siap dipublikasikan.

**Keputusan produk** — Web, Windows, dan Android wajib untuk rilis pertama, sesuai konfirmasi pemilik produk. Prioritasnya editor inti dan sinkronisasi. Community gratis hanya dibuka setelah moderasi siap. Tim bisa memulai R1 pada alur lokal sambil menutup risiko di bawah. Rilis publik masih ditahan.

## Matriks fitur dan platform

**W** wajib lulus sebelum rilis. **B** hanya untuk peserta beta yang diberi akses. **T** ditunda dari rilis pertama. Huruf menunjukkan target, bukan hasil pengujian. Pemilik ditetapkan per peran karena daftar anggota tim belum tersedia. QA menjalankan skenario dari setiap baris W di ketiga platform dan melampirkan hasil per perangkat. Tautan menunjuk ke pengujian atau acuan implementasi. Hasil aktual ada di bagian bukti.

| Fitur | Web | Windows | Android | Pemilik | Cara uji dan acuan |
|---|:---:|:---:|:---:|---|---|
| Akun dan pemulihan | W | W | W | Auth | [Daftar dan masuk](../test/features/auth/auth_screen_test.dart) dengan email lokal, konfirmasi, keluar, buka [tautan reset](../test/features/auth/auth_recovery_contract_test.dart), ganti sandi, coba ulang tautan lama. |
| Proyek dan sesi | W | W | W | Data | [Buat dan buka proyek](../test/data/local/project_session_test.dart), ganti akun, pastikan akun kedua tidak melihat data akun pertama. |
| Canvas dan teks | W | W | W | Editor | [Pilih, transformasi, dan tampilkan teks](../test/features/canvas/canvas_golden_test.dart), edit, undo/redo, periksa posisi setelah buka ulang. |
| Gambar | W | W | W | Media | [Simpan PNG](../test/features/media/media_artifact_store_test.dart), pindahkan, mulai ulang aplikasi tanpa jaringan dan cocokkan gambar. |
| Simpan otomatis | W | W | W | Data | [Ubah canvas](../test/features/canvas/autosave_controller_test.dart), tunggu indikator tersimpan, tutup paksa dan [buka ulang penyimpanan](../test/data/local/durable_project_store_test.dart). |
| Pemulihan dokumen | W | W | W | Data | [Pilih versi lama](../test/features/history/recovery_browser_test.dart), pulihkan dan cocokkan isi serta lampiran. |
| Ekspor | W | W | W | Editor | [Ekspor dan buka hasil](../test/features/import_export_test.dart), cek teks dan gambar, batalkan lalu [coba lagi](../test/features/export_recovery_test.dart). |
| Sinkronisasi proyek | W | W | W | Backend | [Edit offline](../test/features/backend_sync_test.dart), sambungkan lagi dan lihat perubahan di perangkat kedua. Ulangi dengan konflik dan izin dicabut. |
| Template bawaan | W | W | W | Editor | [Pilih template](../test/features/templates/template_picker_dialog_test.dart), buat dua proyek, edit satu, pastikan lainnya tetap sama. |
| Community gratis | B | B | B | Produk dan Moderasi | [Pemilih template](../lib/features/templates/presentation/template_picker_dialog.dart) masih memiliki placeholder. Uji penerbitan, salinan lintas akun, laporan, dan penarikan di R2–R3. |
| AI | B | B | B | AI | [Kontrak alur AI](../test/features/ai/ai_workflow_contract_test.dart), kuota, pembatalan, dan penolakan akun di luar beta. |
| Generasi video | B | B | B | Media | [Penyedia video](../test/features/ai/video_provider_test.dart), kegagalan pekerjaan, percobaan ulang dan akses artefak. |
| Pratinjau GLB | B | B | B | 3D | [Kemampuan renderer](../test/features/model3d/model3d_renderer_capability_test.dart), impor, orbit, lepas sumber daya, dan kegagalan GPU tanpa menutup editor. |
| Meeting | B | B | B | Realtime | [Siklus meeting](../test/features/meeting/meeting_lifecycle_integration_test.dart), masuk, tolak izin mikrofon, putus, sambung, dan keluar. |
| Diagram lanjutan (Mermaid) | B | B | B | Editor | [Validasi sumber Mermaid](../test/features/mermaid/mermaid_contract_test.dart) dan [bentuk dasar](../test/features/diagrams/native_diagram_creation_test.dart). Uji buka ulang dan ekspor. |
| Kolaborasi serentak | B | B | B | Realtime | [Transport](../test/features/collaboration/supabase_collaboration_transport_test.dart) dan [CRDT](../test/features/collaboration/crdt_engine_test.dart), dua editor dan satu akun tanpa izin. |
| Langganan dan marketplace berbayar | T | T | T | Produk dan Keuangan | [R5–R6](varian-roadmap.md), belum ada transaksi nyata dalam cakupan beta. |
| CMS editorial dan plugin pihak ketiga | T | T | T | Produk | [R7](varian-roadmap.md). Moderasi dasar tetap wajib sebelum Community dibuka. |

**Pilihan beta Community** — satu template canvas Varian berbasis [ProjectTemplate](../lib/features/templates/domain/project_template.dart) dengan teks dan gambar PNG. Item mandiri pertama berupa PNG statis. Gunakan data sintetis dan aset milik sendiri. Sebelum lintas akun, salin aset dan petakan ulang referensinya sesuai [kebijakan artefak](artifact-ownership-and-gc-policy.md). Jangan mengirim JSON proyek privat secara langsung.

### Kontrol beta di kandidat rilis

- [Keputusan akses Flutter](../lib/app/beta_access.dart) mensyaratkan build profil/rilis dengan `--dart-define=VARIAN_BETA=true` dan akun nonanonim dengan nilai boolean `app_metadata.varian_beta = true`. Build publik biasa tidak membuka fitur ini. Debug memungkinkan pengembangan lokal. Akses server selalu diperiksa terpisah.
- Panel AI, pembuatan AI Flow, editor Mermaid, tampilan GLB di canvas, dan kontrol live mengikuti batas beta. Bentuk dasar, penyimpanan, pembacaan karya dan pemeriksaan izin proyek tetap diperlukan. Item lama tetap disimpan. GLB menampilkan nama berkas saat pratinjau dinonaktifkan.
- [Pemeriksaan server](../supabase/functions/_shared/beta_access.ts) menggunakan identitas dari Auth. Blokir pekerjaan video baru, pembuatan dan percobaan ulang 3D, serta penerbitan token meeting sebelum akses ke penyedia. Tetap periksa kepemilikan untuk membaca atau membatalkan pekerjaan sebelumnya. Kunci AI milik pengguna yang menghubungi penyedia langsung berada di luar kendali server Varian.
- Kedua jalur klien memakai channel canvas privat. [Kebijakan tambahan](../supabase/migrations/20261219090000_limit_canvas_broadcast_to_beta.sql) mempersempit izin broadcast canvas tanpa memberikan keanggotaan proyek. Perubahan klaim pada JWT memerlukan pembaruan sesi dan penyambungan ulang. Jangan mengandalkan pencabutan instan pada koneksi aktif.
- Sebelum distribusi, siapkan peserta melalui admin tepercaya, tinjau SQL dan diff fungsi, uji pada lingkungan terisolasi dengan klien lama serta baru, lalu koordinasikan peralihan channel. Klien lama di channel publik dan baru di channel privat tidak saling menerima broadcast. Verifikasi kebijakan channel publik di proyek tujuan. Tahan fitur jika akses langsung atau biaya belum terkendali. Tidak ada perubahan produksi pada R0.

## Perangkat, beban uji, dan target awal

| Platform | Acuan | Langkah khusus |
|---|---|---|
| Web | Chrome 159, Windows 10 x64, Core i5-13450HX, RAM sekitar 20 GiB | Profil terisolasi, lebar 390, 600 dan 1440 piksel logis, muat ulang tab dan buka ulang browser untuk memeriksa IndexedDB. |
| Windows | Mesin yang sama, aplikasi desktop x64 | Jalankan build tersendiri pada skala 100% dan 150%, uji restart proses, SQLite, file lokal serta pemilih tujuan ekspor. |
| Android | AVD Pixel 8 Pro API 34 tersedia dengan WHPX. Acuan penerimaan yang diusulkan berupa ponsel fisik Android 14, RAM 6 GB, 60 Hz | Uji latar belakang, proses dihentikan, tautan aplikasi, rotasi, input sentuh, izin media dan GLB. Ukur frame pada ponsel fisik dalam mode profile. |

Gunakan [skenario benchmark repo](../lib/features/performance/domain/creative_studio_benchmark.dart). Beban kecil berisi 250 node, 8 gambar, 2 goresan raster, 1 video dan 1 GLB. Beban besar berisi 5.000 node, 80 gambar, 12 goresan, 4 video dan 2 GLB. Untuk jalur wajib gunakan salinan tanpa video dan GLB, lalu jalankan versi lengkap secara terpisah di beta. Rekam ukuran byte dan identitas fixture agar tiap platform memakai masukan sama.

| Metrik | Target kerja R0 yang diusulkan | Metode |
|---|---|---|
| Buka proyek lokal | p95 ≤ 1,5 detik kecil dan ≤ 4 detik besar | Dari pilih proyek hingga canvas merespons input. Catat startup dingin terpisah. |
| Simpan lokal | p95 ≤ 500 ms kecil dan ≤ 2 detik besar | Dari mulai penulisan hingga penyimpanan permanen mengonfirmasi. Catat jeda autosave terpisah. |
| Interaksi | p95 ≤ 16 ms kecil dan ≤ 32 ms besar | Catat frame saat pan dan zoom selama 30 detik. |
| Integritas dan akses | 0 kehilangan data, 0 pembacaan tanpa izin, 0 kegagalan akhir pada alur wajib | Jalankan 30 siklus per beban dan platform. Urutkan durasi dan ambil sampel ke-29 untuk p95. Laporkan kegagalan dan retry terpisah. |
| Biaya beta | Batas kerja awal Rp10.000 per pengguna aktif per 30 hari untuk storage dan transfer. Rp0 untuk AI, render, dan meeting berbayar selama pengujian lokal. | Hitung biaya terukur per akun dan rata-rata kelompok. Peringatan 80%, hentikan operasi baru berbiaya saat mencapai plafon tanpa menghalangi akses ke karya. |

Plafon merupakan asumsi perencanaan. Belum ada otorisasi belanja, penerapan batas tagihan, atau pengukuran biaya aktual. Produk dan Keuangan perlu memvalidasinya dengan harga penyedia serta volume beta sebelum mengaktifkan layanan berbayar.

## Bukti pemeriksaan 19 Desember 2026

### Lokal

- Flutter 3.44.8 dan Dart 3.12.2. Instalasi sesuai lockfile lulus. **408 tes terpilih lulus di Flutter VM Windows** termasuk pemeriksaan penolakan pekerjaan AI sebelum akses penyedia. Ini belum menguji aplikasi desktop terpasang.
- SQLite berhasil menyimpan dan membuka kembali dokumen setelah store ditutup. Autosave dan riwayat lulus. Pada stack lokal, satu akun sekali pakai berhasil mendaftar, mengonfirmasi email di Mailpit, masuk, keluar, meminta reset, memverifikasi tautan pemulihan, mengganti sandi dan masuk kembali. Pengujian API ini perlu dilengkapi navigasi melalui aplikasi di R1.
- Tes terpilih AI, video, 3D, meeting, diagram, dan kolaborasi lulus di VM. Masing-masing masih memerlukan uji layanan lokal atau perangkat. Pengujian 3D memeriksa geometri, impor, serta keputusan melewati renderer Android saat tidak tersedia. Hasil ini tidak mengukur ANGLE atau kelancaran frame.
- [Probe Dart](../tool/perf_baseline_probe.dart) mencatat median decode/encode JSON 1,61/2,05 ms pada 1.000 node dan 8,53/10,80 ms pada 5.000 node. Probe tidak mencakup I/O, GPU, atau waktu buka aplikasi.
- **34 tes Chrome lulus** untuk pemulihan akun, template, dan keputusan fallback 3D. [Konfigurasi pengujian](../test/flutter_test_config.dart) memisahkan pembanding native dari Web. [Runner Windows](../tool/test_web_windows.py) memperbaiki jalur CanvasKit dan nama tes pada salinan sementara Flutter Tools 3.44.8. SDK asli tetap utuh.
- **34 tes Deno lulus** mencakup beta, meeting, AI video serta 3D. [Uji SQL](../supabase/tests/canvas_beta.sql) pada database lokal dengan migrasi di dalam transaksi membuktikan izin kirim dan baca untuk pemilik beta. Klaim pengguna palsu, string `"true"`, tamu dan nonanggota ditolak. Transaksi diakhiri dengan rollback.
- **Visual** — lima kegagalan awal diselesaikan. Dialog template semula dibungkus dua kali dan dibatasi 460 piksel. [Tes pemilih template](../test/features/templates/template_picker_dialog_test.dart) mencakup 390, 600, dan 1.440 piksel. Empat acuan canvas diperbarui setelah perbandingan gambar dengan perubahan pegangan seleksi di `a74dbb5e` dan kontras di `1b26c1fe`. Toleransi pembanding tetap sama.
- **Android** — [probe canvas](../tool/benchmarks/r0_canvas.dart) memakai CanvasPainter, dua detik pemanasan dan 30 detik pan/zoom per ukuran. Hanya bentuk persegi panjang yang digambar. Hasil emulator debug adalah diagnosis awal, bukan pengukuran penerimaan pada ponsel fisik.

### Pengukuran Android

AVD terisolasi Pixel 8 Pro API 34 x86_64, RAM 2.048 MiB, 1.344 × 2.992, WHPX, Impeller OpenGLES, debug. Durasi p95 memakai `FrameTiming.totalSpan` dari callback frame selama pengukuran.

| Beban | Putaran 1 | Putaran 2 | Target kerja |
|---|---|---|---|
| 250 node | 183,240 ms (470 frame) | 148,183 ms (544 frame) | ≤ 16 ms |
| 5.000 node | 222,796 ms (234 frame) | 107,224 ms (470 frame) | ≤ 32 ms |

**Kedua beban melewati target di emulator.** Analisis Flutter berjalan bersamaan dengan putaran pertama. Pada putaran kedua aplikasi dimulai ulang dan analisis selesai di awal pengukuran. Variasi hasil terlalu besar untuk menyimpulkan hubungan jumlah node dengan kinerja. QA platform dan Editor harus mengukur ulang pada perangkat fisik dengan mode profile, memisahkan waktu build dan raster, lalu menguji beban campuran sebelum menerima Android di R1.

### Supabase tertaut, pemeriksaan baca-saja

| Pemeriksaan | Temuan | Tindak lanjut |
|---|---|---|
| Kesehatan | Proyek, Auth, dan DB berstatus `ACTIVE_HEALTHY`. Endpoint manajemen health melaporkan Realtime `UNHEALTHY`, lalu `ACTIVE_HEALTHY` pada dua pemeriksaan berikutnya. | Backend memeriksa log pada interval kejadian dan merekam kestabilan. Lakukan uji koneksi, putus-sambung, dan otorisasi lintas akun pada lingkungan terisolasi. |
| Riwayat migrasi | Sebelum penambahan R0 ada 78 ID yang sama sampai `20261218013000`. Repo kini memiliki satu tambahan kebijakan beta yang belum diterapkan. Database QA lokal yang sudah berjalan memuat 76 versi sampai `20261209125545`. | Rekonsiliasi dua migrasi Desember di stack QA sebelum menguji publishing dan lampiran. Tidak ada reset. |
| `20260909000000` dan `20260909000001` | Penamaan berbeda. Kedua kolom komentar tersedia. Definisi indeks `comments_project_feedback_thread_idx`, `can_read_project`, `canvas_room_realtime_topic_can_read` dan dua varian `join_collaboration_room` cocok antara QA lokal dan produksi setelah normalisasi spasi tepi baris. | Pertahankan riwayat. Perbandingan terarah ini tidak mencakup seluruh skema. |
| `20261207151424` | [Penanda lokal](../supabase/migrations/20261207151424_require_non_anonymous_auth_remote_ledger.sql) menunjuk [implementasi berikutnya](../supabase/migrations/20261207152000_require_non_anonymous_auth.sql). Definisi `is_non_anonymous_user` sama di QA dan produksi. | Pertahankan uji penolakan tamu di R1. |
| Otorisasi Realtime | Katalog `pg_policies` kini menunjukkan pasangan SELECT/INSERT untuk canvas room, workspace note dan note canvas pada `realtime.messages`. [Tinjauan November](supabase-readiness-review-2026-11-07.md) sebelumnya tidak menemukan kebijakan tersebut. | Uji anggota sah, nonanggota, dan anggota yang izinnya dicabut. Keberadaan kebijakan belum membuktikan hasil runtime. |

Pemeriksaan terakhir terhadap Auth, DB dan Realtime menunjukkan `ACTIVE_HEALTHY`. Tidak ada migrasi, deploy, perubahan akun, atau transaksi di produksi. Pengujian memakai fixture dan layanan lokal.

## Risiko terbuka dan urutan penutupan

| Prioritas | Pemilik | Syarat ditutup |
|---|---|---|
| Kritis · integritas proyek | Data + QA | Ketiga platform menyelesaikan siklus simpan, tutup paksa, pemulihan, dan konflik sinkronisasi tanpa kehilangan isi atau lampiran. |
| Kritis · akun dan akses | Auth + Backend | Alur email lokal, reset sandi, pergantian akun, dan uji lintas akun lulus. Tidak ada akses setelah pencabutan. |
| Tinggi · Realtime dan migrasi | Backend | Tutup tindak lanjut pada tabel Supabase, uji pemulihan koneksi dan pisahkan hasil sinkronisasi biasa dari kolaborasi langsung. |
| Tinggi · perangkat | QA platform | Uji aplikasi Web dan Windows terpasang, ukur Android fisik mode profile serta verifikasi ANGLE dan pemulihan GLB. |
| Tinggi · fitur beta dan biaya | Backend + Produk | Uji pembatasan server dan akun nonpeserta, validasi anggaran, serta buktikan penghentian layanan mahal sebelum beta dibuka. |

## Reproduksi

Jalankan dari root repo dengan Flutter 3.44.8. Perintah VM berikut mereproduksi pilihan tes, bukan seluruh suite CI.

```powershell
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub -r expanded test/features/auth/auth_recovery_contract_test.dart test/features/auth/auth_screen_test.dart test/data/local/durable_project_store_test.dart test/data/local/project_session_test.dart test/features/canvas/autosave_controller_test.dart test/features/history/recovery_browser_test.dart test/features/backend_sync_test.dart test/features/templates test/features/model3d test/features/import_export_test.dart test/features/export_recovery_test.dart test/features/performance test/features/media/media_artifact_store_test.dart test/features/ai/ai_workflow_contract_test.dart test/features/ai/video_provider_test.dart test/features/meeting/meeting_lifecycle_integration_test.dart test/features/diagrams/native_diagram_creation_test.dart test/features/collaboration/supabase_collaboration_transport_test.dart test/features/collaboration/crdt_engine_test.dart test/features/canvas/canvas_golden_test.dart test/app/beta_access_test.dart test/features/canvas/shape_selection_outline_test.dart test/features/ai/ai_service_video_test.dart test/features/meeting/meeting_configuration_test.dart test/features/mermaid/mermaid_contract_test.dart --concurrency=2
python tool/test_web_windows.py test/features/auth/auth_recovery_contract_test.dart test/features/templates/project_template_test.dart test/features/model3d/model3d_renderer_capability_test.dart
deno test --no-lock --allow-env supabase/functions/_shared/beta_access_test.ts supabase/functions/meeting-token/index_test.ts supabase/functions/ai-3d/index_test.ts supabase/functions/ai-video/index_test.ts
deno check --no-lock supabase/functions/ai-3d/index.ts supabase/functions/ai-video/index.ts supabase/functions/meeting-token/index.ts
dart run tool/perf_baseline_probe.dart
python tool/check_markdown_links.py docs/varian-r0.md docs/varian-roadmap.md README.md
```

Untuk menjalankan uji kebijakan pada stack lokal sebelum migrasi beta diterapkan, sisipkan kebijakan di dalam transaksi uji. Jika kebijakan sudah terpasang, jalankan berkas tes SQL saja. Gunakan database lokal yang mendukung rollback.

```powershell
$testSql = Get-Content supabase/tests/canvas_beta.sql -Raw
$policy = Get-Content supabase/migrations/20261219090000_limit_canvas_broadcast_to_beta.sql -Raw
$testSql.Replace('begin;', "begin;`n$policy") | docker exec -i supabase_db_jnpxpylzzskaukgwhuzg psql -U postgres -d postgres -v ON_ERROR_STOP=1
```

Untuk Android gunakan AVD kosong khusus QA. Probe memakai ID paket aplikasi yang sama. Jangan mengganti instalasi pengguna. Jalankan `flutter run -d <id-avd> --debug -t tool/benchmarks/r0_canvas.dart` lalu catat kedua baris `R0_CANVAS` sampai muncul `done`. Untuk pengukuran penerimaan, ulangi dengan `--profile` pada perangkat fisik khusus QA, tanpa beban pengujian lain di host.

Untuk QA interaktif gunakan [panduan stack lokal dan Mailpit](../AGENTS.md). Catat commit, platform, mode build, fixture, durasi, hasil, tautan bukti, dan pemilik untuk setiap skenario. Jangan lampirkan kredensial atau isi proyek pribadi.
