# Roadmap Varian

**Draf per 20 Desember 2026 · Target platform awal Web, Windows, dan Android**

Varian membantu pengguna membuat karya di canvas privat, membagikan versi yang mereka pilih, dan menggunakan karya kreator lain. Di Community, **kreator menentukan apakah setiap template atau item tersedia gratis atau berbayar**. Pengguna dapat memakai item tersebut tanpa memperoleh akses ke proyek asli.

Prioritas saat ini adalah memastikan karya pengguna aman saat disimpan, dibuka kembali, disinkronkan, dan disalin. Siapkan aturan akses dan pencatatan biaya sejak awal. Aktifkan pembayaran setelah alur penggunaan dan biaya terbukti lewat beta.

Nomor versi di bawah merupakan usulan urutan rilis. Setiap tahap boleh dibagi menjadi beberapa rilis kecil. Kotak centang menandai pekerjaan yang perlu dibuktikan, termasuk fitur yang sudah memiliki kode. Catat bukti sebelum mencentangnya.

## Peta rilis

| Tahap | Hasil yang bisa digunakan | Syarat untuk maju |
|---|---|---|
| R0 · Penetapan cakupan | Daftar fitur dan platform untuk rilis pertama | Risiko lama sudah diperiksa ulang |
| R1 · Alpha editor | Membuat, menyimpan, memulihkan, dan mengekspor karya | Tidak ada masalah kritis terbuka pada data atau akses |
| R2 · Fondasi publikasi | Mengubah pilihan konten privat menjadi salinan mandiri | Dua akun di perangkat berbeda berhasil menguji salinan |
| R3 · Beta tertutup | Kreator menerbitkan item gratis, pengguna lain menemukannya dan membuat karya | Alur moderasi dan penanganan insiden teruji |
| R4 · v1.0 | Editor dan Community gratis tersedia untuk publik | Operasional, privasi, dukungan, dan pemulihan siap |
| R5 · v1.x | Paket Pro dan pengelolaan langganan | Pembayaran, kuota, dan perubahan paket konsisten |
| R6 · v1.5 | Kreator menjual item dan menerima pencairan | Transaksi, lisensi, refund, dan pembukuan cocok |
| R7 · v2.x | Koleksi, kurasi, CMS, dan perluasan ekosistem | Setiap investasi didukung data penggunaan |

R1 dan R2 menjadi fondasi bersama. R5 bisa diuji secara terbatas selama R3 jika pencatatan biaya sudah andal. R6 memerlukan Community yang stabil dan sistem transaksi yang teruji. Pembeli tidak wajib berlangganan Pro. Jika Community belum aman saat editor siap, rilis editor terlebih dahulu dan pertahankan Community dalam beta tertutup.

## Titik awal di repositori

| Area | Bukti yang tersedia | Implikasi |
|---|---|---|
| Kesiapan aplikasi | [Laporan milestone September](milestone-progress-breakdown-2026-09-22.md) dan [audit UI November](varian-ui-audit-2026-11-26.md) | Periksa ulang temuan pada versi yang akan dirilis. Laporan lama tidak menetapkan status hari ini. |
| Backend | [Tinjauan Supabase November](supabase-readiness-review-2026-11-07.md) | Verifikasi ulang kesehatan Realtime dan kesesuaian migrasi sebelum mengandalkan sinkronisasi. |
| Template | [Template picker](../lib/features/templates/presentation/template_picker_dialog.dart) dan [model template](../lib/features/templates/domain/project_template.dart) | Slot Community masih ditandai akan datang. Hubungkan ke katalog setelah alur impor siap. |
| Publikasi | [Published snapshot](../lib/features/publishing/domain/published_snapshot.dart) dan [kebijakan kepemilikan artefak](artifact-ownership-and-gc-policy.md) | Duplikasi lokal dapat berbagi referensi file. Publikasi lintas akun memerlukan aset yang tetap bisa diakses secara mandiri. |
| Langganan | [Model penggunaan](../lib/features/governance/domain/usage_billing.dart), [migrasi entitlement](../supabase/migrations/20260914010000_create_workspace_billing_entitlements.sql), [webhook](../supabase/functions/billing-webhook/index.ts) | Hak paket saat ini memakai `project_id`. Webhook generik perlu disesuaikan dan diuji dengan penyedia yang dipilih. |

## R0 · Tetapkan cakupan rilis pertama

**R0 selesai pada 19 Desember 2026** — [Matriks platform, hasil tes, dan risiko R0](varian-r0.md). Web, Windows, dan Android dikonfirmasi wajib. R1 harus membuktikan keandalan aplikasi di perangkat acuan. Rilis publik masih ditahan.

- [x] Buat matriks fitur × platform. Kelompokkan menjadi wajib, beta terbatas, dan ditunda. Cantumkan penanggung jawab dan tautan bukti terakhir untuk tiap baris.
- [x] Prioritaskan akun, proyek, canvas, teks, gambar, simpan otomatis, pemulihan, ekspor, sinkronisasi, dan template. Pilih satu format template dan satu jenis aset sederhana untuk beta Community.
- [x] Uji kelayakan AI, video, 3D, meeting, diagram, dan kolaborasi secara terpisah. Batasi fitur yang belum stabil melalui konfigurasi rilis dan pemeriksaan akses di server.
- [x] Periksa ulang pemulihan akun, performa Android, rendering 3D, status Realtime, serta perbedaan migrasi lokal dan produksi. Catat temuan yang masih berlaku dan rencana perbaikannya.
- [x] Tetapkan perangkat acuan, ukuran proyek uji, batas waktu buka dan simpan, tingkat kegagalan yang bisa diterima, serta anggaran layanan per pengguna beta.

Kontrol beta sudah tersedia di kode dan diuji secara lokal. Penerapan produksi, pengukuran perangkat fisik dan verifikasi biaya aktual mengikuti tahapan rilis berikutnya.

**Selesai bila** daftar wajib disetujui, setiap risiko kritis punya pemilik, dan ada cara menguji setiap alur wajib pada platform yang ditargetkan.

## R1 · Stabilkan editor dan data pengguna

**R1 masih terbuka pada 20 Desember 2026.** [Laporan R1](varian-r1.md) mencatat 5.507 tes Flutter lulus. Windows dan emulator Android 14 berhasil menyelesaikan tiga konflik melalui Supabase Realtime lokal. Kedaluwarsa sesi dan pergantian akun melalui UI Windows lulus dua kali. Emulator lulus 120 siklus simpan dan baca, pemulihan proses dan empat codec. Durasi frame debug melampaui target. Penerimaan Android fisik, pemeriksaan antarmuka lintas platform dan rekonsiliasi biaya 30 hari masih diperlukan.

- [ ] Uji daftar, konfirmasi email, masuk, pemulihan sandi, kedaluwarsa sesi, keluar, dan pergantian akun pada perangkat yang sama.
- [ ] Uji buat proyek, tambah teks dan media, undo/redo, simpan otomatis, tutup paksa, buka ulang, duplikasi, hapus, pulihkan, dan ekspor. Bandingkan isi serta file hasilnya.
- [ ] Uji perubahan saat offline, koneksi putus ketika unggah, konflik dua perangkat, dan percobaan ulang. Tampilkan status simpan yang sesuai dengan kondisi sebenarnya. Uji lokal lulus untuk dokumen offline, PNG terputus, autosave serta konflik Windows dan emulator. Uji file besar dan perangkat fisik masih terbuka.
- [x] Pastikan pemilik, editor, pembaca, tamu, dan pengguna yang dicabut aksesnya hanya dapat melakukan tindakan yang diizinkan. Uji RPC, Storage, dan RLS langsung dengan akun uji pada Supabase lokal.
- [ ] Periksa navigasi keyboard, fokus, kontras, teks panjang, sentuhan, dan layar kecil sesuai [design system Varian](../design-system/varian/MASTER.md).
- [ ] Catat biaya penyimpanan, transfer, AI, render, dan meeting yang ditanggung Varian. Terapkan batas server, pembatasan laju, dan penghentian sementara layanan mahal saat anggaran tercapai.
- [ ] Uji fitur kompleks yang masuk rilis menggunakan [matriks media](media-runtime-matrix-2026-09-13.md), [regresi kolaborasi](collaboration-realtime-regression.md), dan [checklist meeting](video-meeting-release-checklist.md).

**Selesai bila** seluruh alur wajib lulus pada perangkat acuan, hasil memenuhi target R0, dan tidak ada kasus kehilangan data, akses lintas akun, atau kegagalan yang menghalangi pengguna menyelesaikan karya.

## R2 · Pisahkan proyek, publikasi, dan hak akses

### Model yang diusulkan

| Objek | Tanggung jawab |
|---|---|
| Akun dan profil kreator | Akun menyimpan identitas privat. Profil hanya menampilkan informasi yang dipilih kreator. |
| Workspace dan proyek | Workspace mengelola anggota dan kuota bersama. Proyek menyimpan karya asli beserta izin pengeditan. |
| Publikasi dan versi | Setiap versi menyimpan salinan tetap, daftar aset, format, atribusi, dan kebutuhan kompatibilitas. |
| Listing | Halaman katalog berisi judul, pratinjau, kreator, kategori, harga, lisensi, dan versi yang ditawarkan. |
| Perolehan dan lisensi | Mencatat siapa memperoleh versi apa, kapan, dengan syarat apa, baik gratis maupun berbayar. |
| Langganan dan penggunaan | Menentukan akses fitur serta batas layanan untuk periode tertentu. |
| Pesanan dan buku besar | Mencatat pembayaran, komisi, pendapatan kreator, pengembalian dana, dan pencairan. Dibangun di R6. |

### Alur yang harus terbukti sebelum beta

1. Kreator memilih seluruh template atau elemen tertentu. Sistem memeriksa izin publikasi dan hak redistribusi setiap aset.
2. Sistem membuat versi terpisah dengan daftar field yang diperbolehkan. Keluarkan komentar privat, riwayat, identitas kolaborator, token, jalur lokal, dan tautan sementara.
3. Salin atau petakan ulang aset ke penyimpanan publikasi yang memiliki siklus hidup sendiri. Validasi format, ukuran, dependensi, dan konten aktif. Tolak publikasi yang belum lengkap.
4. Kreator melihat pratinjau yang sama dengan calon pengguna. Katalog hanya menampilkan metadata dan pratinjau yang disetujui.
5. Setelah pengguna memperoleh lisensi, server mengizinkan pengambilan versi terkait. Template menjadi proyek baru. Item dapat disisipkan ke proyek yang boleh diedit.
6. Jika impor gagal, pengguna bisa mencoba lagi tanpa memperoleh lisensi ganda atau meninggalkan proyek rusak. Pembaruan kreator tidak menimpa hasil edit pengguna.

### Keputusan teknis sebelum memperluas skema

- [ ] Petakan relasi aktual akun, workspace, dan proyek. Evaluasi paket per workspace dengan beberapa proyek. Jika dipilih, siapkan pemetaan data lama, pemeriksaan hasil migrasi, dan cara pemulihan.
- [ ] Pisahkan izin mengedit proyek, izin menerbitkan, hak memakai layanan Pro, dan lisensi item. Terapkan pemeriksaan di server untuk setiap operasi yang dilindungi.
- [ ] Definisikan lisensi awal, atribusi, penggunaan komersial, larangan menjual ulang sumber, hak atas versi baru, dan prosedur penarikan karena pelanggaran. Periksa [lisensi AI 3D](ai-3d-licensing.md) sebelum menerima aset terkait.
- [ ] Catat pemakaian layanan sekali per operasi berhasil. Tetapkan aturan untuk kegagalan, pembatalan, dan pengembalian kredit.

**Selesai bila** akun A menerbitkan template bergambar, akun B memakainya di perangkat lain, lalu A memperbarui dan menarik listing. Salinan B tetap bisa dibuka dan diedit tanpa akses ke proyek A. Akun C yang belum memperoleh hak tidak dapat mengambil file yang dibatasi.

## R3 · Community gratis dan moderasi dalam beta tertutup

| Permukaan | Kemampuan minimum |
|---|---|
| Community | Jelajahi, cari berdasarkan nama, filter jenis dan kategori, lihat detail, pratinjau, kreator, versi, serta lisensi. |
| Creator Studio | Buat profil, simpan draf, pilih konten, tinjau, kirim untuk moderasi, perbarui versi, tarik listing, dan lihat alasan penolakan. |
| My Library | Pisahkan bookmark dari item yang sudah diperoleh. Buka kembali, buat proyek dari template, atau sisipkan item. |
| Admin internal | Tinjau antrean, setujui, tolak dengan alasan, sembunyikan, pulihkan, dan catat tindakan moderator. |

- [ ] Mulai dengan kreator undangan dan katalog berisi contoh yang hak distribusinya jelas. Semua listing beta gratis. Sembunyikan opsi harga berbayar sampai R6.
- [ ] Terapkan alur draf → ditinjau → terbit atau ditolak. Versi pengganti harus ditinjau sebelum menggantikan versi publik.
- [ ] Sediakan laporan spam, pelanggaran hak cipta, konten berbahaya, dan kebocoran data. Tetapkan petugas, waktu respons, proses banding, serta jalur eskalasi.
- [ ] Batasi unggahan, periksa file, dan pisahkan peran moderator dari akses ke proyek privat. Rekam alasan dan waktu tindakan admin.
- [ ] Amati pengguna baru dari pencarian hingga menyimpan hasil edit. Kumpulkan alasan gagal impor, konten yang sulit ditemukan, dan kendala kreator saat menerbitkan.

**Selesai bila** kreator dan pengguna uji dapat menyelesaikan alur tanpa bantuan tim. Moderator berhasil menangani simulasi pelanggaran sampai penutupan laporan, termasuk menghapus listing dari pencarian dan membatasi akses file bila diperlukan.

## R4 · Peluncuran publik v1.0

- [ ] Siapkan panduan mulai cepat, halaman dukungan, kebijakan privasi, ketentuan layanan, aturan Community, lisensi, serta jalur permintaan penghapusan akun dan data.
- [ ] Tinjau konfigurasi produksi, RLS, Storage, Auth, Realtime, migrasi, dan fungsi yang benar-benar terpasang. Tinjau setiap perubahan sebelum penerapan. Gunakan lingkungan terisolasi untuk pengujian.
- [ ] Uji pemulihan cadangan database dan aset, kompatibilitas dokumen lama, penghentian publikasi baru, dan pemulihan versi aplikasi jika rilis gagal.
- [ ] Aktifkan pemantauan kegagalan simpan, sinkronisasi, impor, biaya layanan, dan antrean laporan tanpa merekam isi karya privat. Tetapkan penerima peringatan.
- [ ] Periksa persyaratan distribusi per platform. Luncurkan bertahap dari kelompok kecil, pantau metrik R0, lalu perluas cakupan.

**Tahan perluasan rilis** jika ditemukan kehilangan karya, kebocoran data, lonjakan biaya tak terkendali, atau ketidakmampuan menangani laporan kritis. Matikan fitur terdampak, pertahankan akses aman ke karya pengguna, dan uji perbaikan sebelum membuka kembali.

## R5 · Subscription dan kredit AI

Mulai dengan Free dan Pro. Tambahkan Team setelah kepemilikan workspace, pengelolaan anggota, dan penagihan kursi teruji. Harga, kuota, serta jumlah kredit ditentukan dari biaya beta dan kesediaan pengguna membayar.

- [ ] Tentukan manfaat per paket, periode kuota, penanganan kelebihan pemakaian, dan batas layanan ketika pembayaran gagal. Bedakan biaya AI yang dibayar Varian dari penggunaan kunci milik pengguna.
- [ ] Pilih penyedia berdasarkan negara, mata uang, pembayaran berulang, kebijakan toko aplikasi, pajak, refund, dan dukungan pembayaran ke kreator. Evaluasi kebutuhan penyedia terpisah untuk marketplace.
- [ ] Bangun halaman paket, checkout uji, riwayat tagihan, pengelolaan metode pembayaran, pembatalan, dan pemulihan pembelian sesuai platform.
- [ ] Validasi notifikasi pembayaran di server. Uji peristiwa duplikat, terlambat, tidak berurutan, dan hilang. Cocokkan status internal dengan catatan penyedia secara berkala.
- [ ] Uji perpanjangan, gagal bayar, masa tenggang, perubahan paket, pembatalan, dan kedaluwarsa. Pengguna tetap dapat membuka dan mengekspor karya saat turun paket. Jelaskan batas unggahan baru saat kuota terlampaui.
- [ ] Tambahkan kredit ekstra hanya jika pola penggunaan mendukungnya. Tampilkan estimasi sebelum proses, saldo, riwayat, dan koreksi untuk pekerjaan gagal.

**Selesai bila** satu siklus tagihan penuh berhasil disimulasikan, selisih penggunaan dapat dijelaskan, dan perubahan paket tidak menghilangkan lisensi marketplace. Mulai penagihan terbatas sebelum memperluas penawaran.

## R6 · Marketplace berbayar dan pencairan kreator

### R6A · Aturan dan kesiapan penjual

- [ ] Tentukan wilayah awal, pihak yang bertanggung jawab atas penjualan, verifikasi kreator, pajak, komisi, biaya transaksi, refund, sengketa, dan jadwal pencairan. Tinjau ketentuan dengan ahli yang sesuai wilayah operasi.
- [ ] Beri kreator pilihan Gratis atau Berbayar per listing. Tampilkan harga akhir, biaya, dan estimasi pendapatan bersih sebelum publikasi. Hanya kreator yang memenuhi persyaratan dapat menerima pembayaran.
- [ ] Tentukan lisensi personal, komersial, atau tim yang didukung. Perubahan gratis menjadi berbayar berlaku untuk perolehan baru. Simpan syarat yang berlaku saat pengguna memperoleh item.

### R6B · Pembelian dan akses

- [ ] Tampilkan filter Gratis/Berbayar, harga, mata uang, lisensi, kompatibilitas, dan kebijakan pembaruan sebelum checkout. Cegah pembelian ulang untuk hak yang sama.
- [ ] Simpan harga, versi, dan lisensi pada pesanan. Minta konfirmasi ulang bila harga berubah sebelum pembayaran. Gunakan nilai yang diverifikasi server.
- [ ] Berikan akses setelah pembayaran terkonfirmasi. Jika pembayaran berhasil tetapi pemberian hak gagal, pulihkan otomatis atau eskalasikan tanpa menagih ulang.
- [ ] Tampilkan bukti transaksi dan item di My Library. Sediakan unduhan ulang sesuai lisensi serta dukungan untuk transaksi tertunda.

### R6C · Pendapatan dan operasional

- [ ] Catat nilai bruto, komisi, biaya, pajak, saldo tertahan, saldo tersedia, refund, sengketa, dan pencairan per mata uang. Koreksi dicatat sebagai transaksi baru agar riwayat tetap utuh.
- [ ] Sediakan laporan penjualan, status verifikasi, metode pencairan, riwayat, serta penanganan pencairan gagal di Creator Studio.
- [ ] Uji refund sebelum dan sesudah pencairan, sengketa, penarikan listing, perubahan harga, dan penutupan akun kreator. Dokumentasikan dampak pada lisensi dan salinan yang sudah digunakan.
- [ ] Cocokkan pesanan, hak akses, saldo kreator, dan laporan penyedia. Siapkan penghentian checkout baru tanpa memutus akses pembelian sah.

**Syarat membuka penjualan** — R6A hingga R6C lulus bersama. Buktikan satu transaksi lengkap dari checkout sampai pencairan dan satu skenario refund. Tidak boleh ada pembayaran ganda, akses berbayar tanpa hak, atau selisih dana yang belum dijelaskan.

## R7 · CMS dan pengembangan ekosistem

| Kebutuhan yang muncul | Langkah yang disarankan |
|---|---|
| Tim konten sering menunggu rilis aplikasi untuk mengubah banner, panduan, atau koleksi unggulan | Tambahkan modul CMS di admin dengan draf, pratinjau, persetujuan, jadwal terbit, dan riwayat versi. |
| Pengguna kesulitan menemukan item relevan | Perbaiki kategori dan pencarian, lalu uji koleksi, mengikuti kreator, trending, dan rekomendasi. |
| Tim membeli lisensi bersama | Tambahkan pustaka tim, jumlah pengguna berlisensi, alih kepemilikan, dan pengelolaan kursi. |
| Kreator meminta format baru | Tinjau keamanan, portabilitas, lisensi, dan biaya per format sebelum menerima kit, GLB, atau workflow AI. |
| Pengguna meminta plugin pihak ketiga | Buat kajian terpisah tentang isolasi eksekusi, izin, tinjauan, distribusi, dan pencabutan plugin. |

**Batas tanggung jawab** — CMS mengelola konten editorial resmi. Creator Studio mengelola karya kreator. Admin menangani moderasi dan operasi. CMS tidak boleh memberi hak pembelian, mengubah saldo, atau membuka proyek privat.

## Pengukuran dan bukti rilis

Tetapkan target awal di R0, ukur selama beta, lalu catat alasan setiap perubahan target. Gunakan data agregat dan hindari isi dokumen, prompt privat, serta informasi pembayaran sensitif.

| Area | Ukuran yang dipantau | Keputusan |
|---|---|---|
| Editor | Persentase proyek berhasil disimpan dan dibuka ulang, waktu buka p95, kasus kehilangan data | Tahan rilis jika karya berisiko hilang. |
| Community | Rasio pengguna yang berhasil mengimpor setelah membuka detail, waktu sampai publikasi pertama, kegagalan per format | Perbaiki alur atau batasi format yang bermasalah. |
| Moderasi | Usia laporan kritis tertua, waktu penyelesaian, banding yang diterima | Sesuaikan kapasitas moderator sebelum memperluas akses. |
| Operasional | Biaya AI, storage, dan transfer per pengguna aktif serta per pekerjaan berhasil | Tetapkan kuota dan harga dari penggunaan aktual. |
| Subscription | Konversi Free ke Pro, perpanjangan, pembatalan, selisih status tagihan | Evaluasi manfaat paket dan keandalan penagihan. |
| Marketplace | Pembelian berhasil, waktu sampai akses tersedia, refund, pencairan gagal, selisih rekonsiliasi | Hentikan jalur transaksi yang tidak konsisten. |

Untuk tiap rilis, simpan catatan berisi commit, platform, lingkungan, skenario, hasil, bukti, masalah tersisa, penanggung jawab, dan keputusan lanjut atau tunda. Ikuti [panduan QA repositori](../AGENTS.md) untuk analisis Flutter, tes, worker demo, dan pemeriksaan tautan. Tambahkan pengujian lintas akun, kebijakan database, serta simulasi penyedia pembayaran sesuai perubahan.

## Urutan kerja pertama

1. Buat matriks R0 dari laporan yang ada dan jalankan ulang alur simpan–pulihkan pada platform target.
2. Telusuri hubungan workspace, proyek, paket, dan pemilik aset. Dokumentasikan keputusan di [catatan arsitektur](decisions/).
3. Buat prototipe lokal satu template teks dan gambar yang bisa digunakan akun lain tanpa akses proyek sumber.
4. Uji prototipe setelah sumber diubah, akses dicabut, dan listing ditarik. Catat kegagalan sebelum memperluas jenis item.
5. Gunakan hasilnya untuk menyusun backlog beta Community. Tunda pemilihan CMS khusus, angka komisi, dan harga final sampai ada bukti kebutuhan.
