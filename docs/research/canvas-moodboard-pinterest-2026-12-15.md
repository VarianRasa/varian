# Mode Jelajah untuk moodboard di canvas Varian

Studi 15 Desember 2026 atas [video Pinterest, pin 612067405656665738](https://id.pinterest.com/pin/612067405656665738/) berdurasi 27 detik. Bagian pertama menjelaskan fitur yang telah dibuat. Catatan pengamatan dan rancangan awal di bawahnya menjelaskan asal keputusan desain.

## Cara memakai Moodboard

1. Pilih **Insert → Moodboard** atau klik kanan area kosong di canvas dan pilih **Moodboard**. Klik atau seret untuk menempatkan tumpukan.
2. Tekan **Add content** pada sampul dan pilih tombol tambah di dalamnya. Editor sub-board menyediakan alat gambar, dokumen, catatan dan daftar tugas. Simpan dan kembali ke canvas.
3. Arahkan pointer ke sampul untuk mengintip hingga enam kartu. Klik dua kali atau tekan **Browse** untuk membuka galeri. Pada perangkat sentuh gunakan tombol tumpukan di galeri lalu tombol pratinjau. Menu konteks sub-board lama juga menyediakan **Browse Moodboard**.
4. Pilih foto untuk memperbesar, menyalin HEX atau mengunduh PNG. Editor dapat memperbarui keterangan dan deskripsi. Gambar mandiri di dalam koleksi juga bisa diduplikasi atau dihapus dengan konfirmasi. Gunakan editor papan untuk gambar yang terhubung ke objek lain. Gambar di canvas utama memiliki menu **View Image Details**.
5. Buka kartu dokumen untuk membaca atau kartu tugas untuk mengubah status centang. Ikon pensil membuka editor papan. Pengaturan menyimpan judul, deskripsi, pratinjau saat disorot dan bayangan kartu. Ukuran kartu merupakan preferensi sementara di galeri desktop.
6. Gunakan **Esc** atau tombol kembali untuk keluar satu tingkat. Akses baca dan kunci objek membatasi perubahan.

### Batas implementasi

Sampul menggunakan `NestedBoardPayload.isMoodboard`. Tampilan galeri mengelompokkan gambar dan teks tanpa mengubah koordinat di editor. [Pratinjau](../../lib/features/canvas/presentation/widgets/moodboard_fan.dart) mengikuti pengaturan pengurangan animasi. [Galeri](../../lib/features/canvas/presentation/widgets/moodboard_explorer.dart) membaca data dari editor aktif. [Detail gambar](../../lib/features/canvas/presentation/widgets/moodboard_image.dart) menghitung palet lokal dari sampel 56 × 56 piksel. Resolusi dan ruang warna berasal dari gambar yang telah didekode. Ukuran berkas tampil bila diketahui. Tanggal asli dan profil ICC tidak dibaca. Ekspor PNG memakai gambar sumber yang didekode, tanpa efek canvas. Dokumen panjang memiliki tampilan baca sederhana. Penyuntingan lengkap tersedia di editor papan.

## Apa yang terlihat

| Waktu | Perubahan di layar | Manfaat bagi pengguna |
| --- | --- | --- |
| 00–06 dtk | Beberapa sampul koleksi bergantian memperlihatkan foto dan kartu teks yang melebar seperti kipas. Kartu lain meredup. Isi kembali menciut saat fokus berpindah. | Membandingkan isi beberapa koleksi tanpa membuka semuanya. |
| 06–08 dtk | Koleksi “The Cottage” memenuhi layar. Foto beragam ukuran berjajar di kiri, dokumen dan catatan di kanan. | Meninjau referensi visual dan materi tertulis dalam satu ruang. |
| 08–11 dtk | Foto berada di tengah, empat sampel warna di kiri, resolusi, ukuran berkas, tanggal dan profil warna di kanan. Teks di bawah foto dapat digulir. Ada tombol kembali dan bilah aksi mengambang. | Memeriksa gambar beserta konteksnya. |
| 11–16 dtk | Tampilan kembali ke koleksi beberapa kali. Saat foto merah lalu foto kursi dibuka, palet ikut berubah. | Membandingkan karakter warna antarreferensi. |
| 16–21 dtk | Kartu “Things I need” terbuka sebagai halaman. Terlihat judul, paragraf dan daftar centang per ruangan. Halaman digulir lalu kembali ke kumpulan kartu. | Membaca dokumen panjang tanpa memperbesar seluruh canvas. |
| 21–27 dtk | Pengguna kembali ke papan utama, membuka ilustrasi kucing dengan enam sampel warna, lalu kembali ke papan. | Detail gambar juga berguna untuk aset di luar koleksi. |

Rekaman memperlihatkan hasil interaksi. Pemicu persisnya, cara menghitung palet, pengaturan layout otomatis, penyimpanan perubahan checklist dan fungsi ikon bawah tidak dapat dipastikan. Ikonnya menyerupai salin, unduh dan hapus. Jangan mengaktifkan tindakan destruktif berdasarkan bentuk ikon saja.

## Alur yang diusulkan

Tambahkan **Jelajah** pada menu konteks sub-board dan **Lihat detail** pada gambar di papan utama maupun sub-board. Pertahankan klik ganda saat mengedit. Di Varian, klik ganda gambar sudah membuka crop, sub-board dan daftar tugas membuka editor langsung, sedangkan dokumen membuka editor dokumen.

1. **Intip koleksi.** Saat pointer berhenti di sampul atau pengguna memfokuskan tombol pratinjau lewat keyboard, tampilkan beberapa thumbnail dan jumlah item tersisa. Di layar sentuh gunakan tombol Intip. Tutup saat pointer meninggalkan sampul beserta pratinjaunya atau saat pengguna menekan Esc. Jangan munculkan ketika pengguna menyeret objek.
2. **Buka koleksi.** Tampilkan semua kartu dalam susunan baca sementara. Pertahankan urutan sumber di tiap kelompok. Saat layar sempit, susun foto dan teks vertikal. Tampilkan nama koleksi dan tombol kembali. Sediakan aksi terpisah untuk beralih ke editor yang sudah ada.
3. **Buka satu item.** Foto tampil utuh dengan keterangan dan metadata. Pada ponsel letakkan palet dan metadata di bawah gambar. Dokumen tampil sebagai halaman yang dapat digulir dengan judul dan status centang. Membaca tidak mengubah isi.
4. **Kembali satu tingkat.** Esc, tombol kembali dan navigasi sistem menutup detail sebelum koleksi. Kembalikan posisi gulir, fokus keyboard, pan, zoom dan seleksi asal. Untuk gambar di papan utama, tutup langsung ke papan itu.

## Peta implementasi

| Bagian | Kode yang dapat digunakan | Pekerjaan baru |
| --- | --- | --- |
| Aksi canvas | [CanvasEditorSurface](../../lib/features/canvas/presentation/widgets/canvas_editor_surface.dart) dan metode `_handleDoubleTap`, `_openNestedBoardEditor`, `_openDocumentEditor` | Tambah aksi menu yang membuka tampilan baca. Cegah klik pada pratinjau diteruskan menjadi drag atau seleksi di belakangnya. |
| Koleksi | [NestedBoardPayload](../../lib/domain/models/node_payload.dart) menyimpan `subNodes`, `subEdges` dan `boardName`. [NestedBoardEditorHost](../../lib/features/canvas/presentation/widgets/nested_board_editor_host.dart) sudah memisahkan viewport dan seleksi editor anak. | Gunakan ID node untuk membaca isi terbaru. Hitung posisi thumbnail di lapisan tampilan. Jangan mengubah koordinat anak, koneksi atau riwayat undo. Tampilkan tipe yang belum didukung sebagai kartu berlabel. |
| Gambar | [ImagePayload](../../lib/domain/models/node_payload.dart) memiliki `caption`, `description`, `mimeType` dan `byteLength` opsional. [FilePreviewScreen](../../lib/features/canvas/presentation/widgets/file_preview/file_preview_screen.dart) memakai `InteractiveViewer` untuk gambar berkas. | Gunakan ulang komponen zoom setelah memisahkannya dari layar berkas. Resolusi berasal dari gambar asli. Sembunyikan kolom yang tidak tersedia. Jangan menganggap tanggal unggah sebagai tanggal pemotretan. |
| Dokumen | [QuillDocumentAdapter](../../lib/features/document/utils/quill_document_adapter.dart) memetakan status centang. [DocumentEditorScreen](../../lib/features/document/presentation/document_editor_screen.dart) menangani penyuntingan. | Render isi dalam mode baca dan arahkan aksi Edit ke editor sesuai tipe serta izin. Pertahankan perbedaan dokumen dengan node `todoList`. |
| Navigasi dan visual | [ViewportNotifier](../../lib/features/canvas/state/viewport_provider.dart), [tema](../../lib/app/theme.dart) dan [pedoman desain](../../design-system/varian/MASTER.md) | Simpan keadaan jelajah secara lokal per tampilan. Gunakan AppMotion dan token Varian. Saat animasi dikurangi, tampilkan hasil akhir tanpa gerakan kipas atau zoom. |

## Urutan pengerjaan dan kriteria selesai

**Tahap 1 — Jelajah dan kembali.** Mulai dari sub-board yang sudah berisi dua foto dan satu dokumen. Buka koleksi, foto, kembali, buka dokumen, gulir lalu kembali dua tingkat. Posisi awal harus sama dan dokumen tidak ditandai berubah. Ulangi dari gambar langsung di canvas. Periksa juga koleksi kosong, akses hanya baca, gambar gagal dimuat dan item yang dihapus kolaborator saat terbuka.

**Tahap 2 — Palet gambar.** Ambil 4–6 warna dominan dari salinan kecil gambar yang sudah dapat dibaca secara sah. Abaikan piksel transparan dan gabungkan warna serupa. Gunakan lebih sedikit sampel bila warna terbatas. Simpan cache lokal berdasarkan identitas dan versi aset. Buang hasil lama jika pengguna berganti gambar. Jika browser hanya dapat menampilkan gambar tanpa akses piksel, tetap tampilkan fotonya. Usulan tambahan untuk Varian adalah menyalin HEX dari sampel berlabel. Uji gambar monokrom, transparan dan pergantian foto dengan cepat.

**Tahap 3 — Pratinjau kipas.** Batasi jumlah thumbnail yang dirender, tampilkan sisa jumlah kartu dan balik arah bukaan di tepi layar. Uji pointer, sentuhan, keyboard, zoom ekstrem dan mode minim animasi. Tidak boleh ada perubahan posisi objek setelah pratinjau ditutup.

Perluas [tes sub-board](../../test/features/nested_board/nested_board_editor_test.dart), [pratinjau berkas](../../test/features/file_card/file_preview_screen_test.dart), [dokumen](../../test/features/document/document_editor_test.dart) dan [crop](../../test/features/media/image_crop_screen_test.dart). Tambahkan tes navigasi lintas tingkat untuk alur tahap 1. Rancangan awal memakai data proyek yang sudah ada dan tidak memerlukan perubahan skema Supabase.
