# Ringkasan Proyek **Varian** (Persiapan Wawancara Magang Mobile App)

Dokumen singkat ini disusun untuk membantu menjawab pertanyaan wawancara magang posisi **Mobile App Developer** (MagangHub) terkait proyek **Varian** yang tercantum di CV.

---

## 1. Elevator Pitch (Jawaban "Ceritakan Proyek Ini" dalam 30 Detik)
> **Varian** adalah aplikasi workspace visual berbasis **infinite canvas** yang dibangun dengan **Flutter** (multi-platform: Android, iOS, Web, dan Desktop). Aplikasi ini menggabungkan papan kanvas kolaboratif, catatan (notes), pratinjau media/dokumen/model 3D (`.glb`), video meeting, serta integrasi AI generatif/agent dalam satu ruang kerja, dengan backend **Supabase** dan penyimpanan lokal **offline-first** menggunakan **Drift (SQLite)**.

---

## 2. Tech Stack & Arsitektur Singkat

| Komponen                | Teknologi yang Digunakan                                                                                | Peran di Proyek                                                                             |
| :---------------------- | :------------------------------------------------------------------------------------------------------ | :------------------------------------------------------------------------------------------ |
| **Framework**           | Flutter (Dart)                                                                                          | Single codebase untuk Mobile (Android/iOS), Web, dan Desktop                                |
| **Arsitektur**          | Feature-based (`app/`, `data/`, `domain/`, `features/`)                                                 | Memisahkan UI (`presentation`), state (`state`), bisnis (`domain`), dan akses data (`data`) |
| **State Management**    | **Riverpod** (`flutter_riverpod`)                                                                       | Mengelola state reaktif, dependency injection, dan memudahkan mocking saat testing          |
| **Routing & Deep Link** | **GoRouter** + `app_links`                                                                              | Navigasi berbasis URL, auth guard/redirect, dan share link / deep linking                   |
| **Local Storage**       | **Drift (SQLite)**, `shared_preferences`, `flutter_secure_storage`                                      | Menyimpan proyek secara lokal (durable store), preferensi, dan kredensial sensitif          |
| **Backend & Auth**      | **Supabase** (`supabase_flutter`)                                                                       | Autentikasi, database Postgres + RLS (Row Level Security), Storage, dan Edge Functions      |
| **Fitur Kompleks**      | `three_js` (3D GLB), `media_kit` / `video_player`, `livekit_client` / `flutter_webrtc`, `flutter_quill` | Viewer 3D, pemutar video/audio, video meeting real-time, dan rich-text editor               |

---

## 3. Poin Penting dari Sisi Mobile App (Sering Ditanya)

1. **Kenapa pakai Flutter?**
   - Satu codebase untuk Android, iOS, Web, dan Desktop sehingga efisiensi pengembangan tinggi, UI konsisten dengan Material 3 design tokens (`AppTokens`, `AppSpacing`, `AppResponsive`).
2. **Bagaimana menangani perbedaan layar Mobile vs Desktop/Web?**
   - Menggunakan helper responsif (`lib/app/responsive.dart`) dan token desain terpusat (`lib/app/theme.dart`) agar layout, ukuran kontrol sentuh, dan panel editor menyesuaikan ukuran layar.
3. **Bagaimana pengelolaan data & offline capability?**
   - Data proyek disimpan lebih dulu secara lokal menggunakan **Drift (SQLite)** dan **Capture Inbox** lokal, lalu disinkronkan ke **Supabase** (cloud autosave) saat terhubung.
4. **Bagaimana keamanan data di sisi client?**
   - Kredensial/token sensitif tidak ditaruh di kode atau commit, memakai `flutter_secure_storage` untuk secret lokal, dan di backend memakai **Supabase RLS** serta validasi input/URL di batas jaringan.
5. **Bagaimana memastikan kualitas & mencegah bug?**
   - Menggunakan `flutter analyze` (linting), `dart format`, serta unit & widget test (`flutter test`) menggunakan fake/mock client sehingga logika UI dan state bisa diuji tanpa harus menembak server produksi.

---

## 4. Contoh Pertanyaan Wawancara & Jawaban Singkat

### Q1: "Apa bagian paling menantang di proyek ini?"
**Jawaban singkat:**
Mengelola performa dan sinkronisasi state pada kanvas yang berisi banyak tipe node berbeda (gambar, teks, diagram, video, hingga model 3D `.glb`) sekaligus menjaga agar penyimpanan lokal (Drift) tetap sinkron dengan cloud (Supabase) dan mendukung kolaborasi.

### Q2: "Kenapa memilih Riverpod dibanding BLoC atau Provider?"
**Jawaban singkat:**
Riverpod aman dari runtime error (compile-safe), tidak bergantung pada `BuildContext`, mudah di-override saat unit/widget testing (untuk mock service/Supabase), dan rapi dipakai pada proyek dengan banyak fitur terpisah.

### Q3: "Bagaimana cara kerja autentikasi dan keamanannya?"
**Jawaban singkat:**
Menggunakan **Supabase Auth** dengan proteksi route lewat `GoRouter` redirect. Di database, akses tabel dibatasi menggunakan **Row Level Security (RLS)** sehingga user hanya bisa mengakses proyek miliknya atau room kolaborasi yang diizinkan, sedangkan link publik hanya membaca snapshot yang sudah dipublikasikan melalui RPC khusus.

### Q4: "Bagaimana jika aplikasi dibuka di HP dengan koneksi internet lambat/putus?"
**Jawaban singkat:**
Proyek dan catatan/inbox disimpan di penyimpanan lokal (**Drift / SQLite**) terlebih dahulu, sehingga user tetap bisa membuka dan mengedit proyek lokal, sementara fitur cloud sync/kolaborasi/AI tetap divalidasi status koneksinya agar tidak merusak data.

### Q5: "Apa kontribusi atau fokus utama kamu di proyek ini?" *(Sesuaikan dengan peranmu)*
**Tips menjawab jujur & jelas:**
Sebutkan 1–2 modul spesifik yang paling kamu kuasai (misalnya: *UI & responsive layout*, *integrasi Auth/Supabase*, *fitur Notes / Capture Inbox*, *state management dengan Riverpod*, atau *testing & bug fixing*). Jangan mengklaim bagian yang tidak kamu pahami cara kerjanya.

---

## 5. Checklist Cepat Sebelum Wawancara
- [ ] Siapkan 1–2 fitur spesifik yang paling kamu pahami alurnya dari UI → State (Riverpod) → Data (Drift/Supabase).
- [ ] Ingat perbedaan mendasar: **Riverpod** (state/DI), **GoRouter** (navigasi/redirect), **Drift** (DB lokal SQLite), **Supabase** (Auth/Postgres/Storage/Edge Functions).
- [ ] Siapkan cerita tentang **1 bug/masalah nyata** yang pernah kamu selesaikan di proyek ini dan bagaimana cara debugging-nya (`flutter analyze`, `flutter test`, atau cek state).
