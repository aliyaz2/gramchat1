# GramChat Messenger v1.2.6 (Supabase + database lokal)

## Cara kerja data
- **Supabase** (akun, kontak, grup, komunitas, saluran, centang, status, sinyal panggilan, penerusan pesan, file di Storage).
- **Database lokal di perangkat (IndexedDB)**: riwayat chat, foto/video/dokumen/suara, dan riwayat panggilan.
- Server hanya meneruskan pesan. Setelah penerima menyimpan salinan lokal dan pesan sudah dibaca, aplikasi memanggil `gramchat_ack_local`, lalu server menghapus pesan itu (dan file medianya).
  - Chat pribadi: dihapus saat sudah **dibaca** dan pengirim + penerima sudah menyimpan.
  - Grup: dihapus saat **semua anggota aktif** sudah menyimpan. Anggota yang lama tidak online menahan pembersihan.
- **Konsekuensi:** ganti HP atau hapus data browser tanpa cadangan = pesan yang sudah dibersihkan dari server hilang. Pakai Setelan > Data lokal > Ekspor. Cadangan hanya teks dan daftar panggilan, tanpa foto/video.
- "Hapus untuk semua" dan "Edit pesan" hanya berlaku selagi pesan masih ada di server.

## Hapus riwayat panggilan
Tab Panggilan: tombol 🗑 per baris dan "Hapus semua riwayat". Dihapus dari akunmu saja (lokal, plus tabel `gramchat_hidden_call_history` agar perangkat lain ikut). Riwayat lawan bicara tidak terpengaruh.

## Pasang (urutan)
1. **Backup** project Supabase.
2. SQL Editor, urut: `supabase/1_...` (hanya jika project masih kosong), `2_...` (jika belum pernah dijalankan), lalu **`3_GRAMCHAT_V125_UPGRADE.sql`**. File 3 aman dijalankan ulang.
3. Authentication > Email: matikan "Confirm email". Storage: bucket `media`. Realtime aktif.
4. Pastikan `SUPABASE_URL` dan `SUPABASE_ANON_KEY` di bagian `CONFIG` pada `index.html` menunjuk ke **project yang sama** dengan tempat SQL dijalankan (nilai bawaan diambil dari paketmu). Hanya kunci `sb_publishable_...`; jangan pernah `service_role`.
5. Deploy folder ini ke Vercel/GitHub Pages (HTTPS).
6. Akun resmi: daftar lewat aplikasi dengan username `owneraliyaz.id` dan `gramchat.id`, lalu jalankan SQL provisi di bagian bawah file 3. Sandi dipilih sendiri di aplikasi dan tidak ditulis di kode. `admin123` terlalu lemah untuk akun Owner di server publik.

## Yang sudah diuji
- File 3 dijalankan di Postgres lokal kosong setelah file 1 dan 2 (bukan project Supabase kamu), termasuk dijalankan dua kali. Lalu diuji dengan beberapa pengguna: hanya Owner bisa mengatur centang; permintaan kontak; komunitas (pengumuman hanya admin, anggota biasa hanya melihat teman bersama); saluran (pemilik tidak melihat pengikut, tautan admin sekali pakai, pengikut baru tidak melihat postingan lama); pembersihan pesan setelah dibaca dan disimpan; sembunyikan riwayat panggilan. Lihat `tes/`.
- `index.html` lolos cek sintaks dan cek identifier belum terdefinisi.

## Belum diuji / belum ada
- **Belum dijalankan di project Supabase asli**, dan **tampilan belum dicoba di browser/HP**, termasuk IndexedDB, unduh media, panggilan WebRTC, dan Realtime.
- Penyimpanan Storage lewat SQL: file media dihapus klien lewat API setelah baris pesan terhapus. Perlu dicek di project kamu.
- Belum ada: pembersihan otomatis 24 jam, sistem ban di UI, login dengan ID, ganti sandi Owner wajib, pemulihan akun tanpa email, privasi status 6 opsi.
- Tabel `profiles` terbaca semua pengguna (dari schema dasar), jadi privasi ID anggota komunitas dijaga aplikasi, bukan database.


## Upgrade v1.2.7 — Owner, Supabase, dan hapus akun

1. Deploy folder ini ke hosting HTTPS (Vercel/GitHub Pages). `index.html` sudah berisi URL project Supabase dan publishable key dari paket sumber.
2. Pastikan project Supabase yang digunakan adalah project dengan URL `https://ajthvhycqpdbajckgsgj.supabase.co`. Jangan mengganti publishable key dengan `service_role`.
3. Di Supabase SQL Editor, jalankan migration secara berurutan jika belum pernah: `1_schema_dasar_dari_paketmu.sql`, `2_upgrade_existing_dari_paketmu.sql`, `3_GRAMCHAT_V125_UPGRADE.sql`, lalu `4_OWNER_DAN_HAPUS_AKUN.sql`. Jika migration 1–3 sudah pernah diterapkan, jalankan hanya file 4.
4. Daftarkan akun dengan username persis `owneraliyaz.id`, `gramchat.id`, dan `aliyazgochat.id` (huruf kecil). Trigger SQL akan menetapkan role Owner, centang hitam, dan password awal `admin123`. Untuk tiga akun yang sudah ada, file 4 mengatur ulang password menjadi `admin123`.
5. Ketika Owner login dengan password awal, aplikasi meminta mengganti password menjadi minimal 8 karakter.
6. Semua pengguna dapat membuka Setelan dan memakai tombol Hapus akun di bagian paling bawah. Penghapusan permanen memanggil RPC `delete_my_gramchat_account`.

**Penting:** ZIP tidak dapat menjalankan SQL ke akun Supabase secara otomatis. Jalankan file SQL 4 di dashboard Supabase agar hak Owner, password awal, dan RPC hapus akun benar-benar aktif. Jika username Owner belum terdaftar, buat akun itu terlebih dahulu setelah trigger file 4 terpasang; password awalnya akan menjadi `admin123`.

**Batas verifikasi:** Kode dan file paket dapat diperiksa secara lokal, tetapi koneksi langsung ke project Supabase, kredensial, kebijakan RLS, dan tampilan hosting hanya dapat dipastikan setelah SQL dijalankan dan situs dibuka pada project tersebut.
