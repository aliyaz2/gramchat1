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


## Upgrade v1.2.6 — Owner dan hapus akun

Jalankan `supabase/4_OWNER_DAN_HAPUS_AKUN.sql` di Supabase SQL Editor setelah ketiga akun Owner (`owneraliyaz.id`, `gramchat.id`, `aliyazgochat.id`) terdaftar. SQL ini menetapkan ketiganya sebagai Owner, memberi centang hitam, dan mengatur password awal menjadi `admin123`. Masing-masing Owner dapat mengganti password dari Setelan.

Semua pengguna dapat menghapus akun sendiri melalui Setelan paling bawah. Fitur ini memanggil RPC `delete_my_gramchat_account`; pastikan SQL upgrade tersebut sudah dijalankan. Penghapusan akun bersifat permanen.
