# GramChat Messenger v1.2.5 (Supabase + database lokal)

`index.html` ada di **root** folder ini. Untuk Vercel/Netlify, upload isi folder ini (bukan folder pembungkusnya).
Project Supabase yang dipakai: `https://nqehkwlsfhhecemyvplp.supabase.co` (kunci publishable sudah terpasang di `CONFIG`, bagian atas script `index.html`).

## Langkah pasang
1. Di Supabase project **nqehkwlsfhhecemyvplp**, SQL Editor, jalankan berurutan (backup dulu):
   `supabase/1_...sql`, `2_...sql`, `3_GRAMCHAT_V125_UPGRADE.sql`, `4_GRAMCHAT_V125_OWNERS.sql`.
   File 3 dan 4 aman dijalankan ulang. File 1 dan 2 dari paket produksimu.
2. Authentication > Providers > Email: matikan **Confirm email** (pengguna baru mendaftar dengan username, bukan email asli).
3. Storage: pastikan bucket `media` ada (dibuat oleh file 1). Realtime aktif.
4. Deploy folder ini ke Vercel (preset **Other**, tanpa build command) atau Netlify (seret folder).

## Akun Owner (dibuat oleh file 4)
| Username | ID | Peran | Centang |
|---|---|---|---|
| owneraliyaz.id (pemilik website) | ALIYAZGRP | Owner | Hitam |
| gramchat.id | GRAMCHAT | Owner | Hitam |
| aliyazgochat.id | ALYGOAT | Owner | Hitam |

- Sandi awal ketiganya **admin123**. Sandi itu tertulis di file 4 dan lemah, jadi aplikasi **memaksa ganti sandi** saat pertama masuk. Server juga mengunci kuasa Owner dan pembuatan konten baru sampai sandi benar-benar diganti.
- Menjalankan file 4 lagi akan mereset sandi ketiga akun itu ke admin123 dan mewajibkan ganti sandi lagi.
- Semua Owner dapat memberi, mengganti, atau mencabut centang (merah, hijau, biru, kuning, ungu, hitam). Pengguna biasa tidak bisa.
- Login: username (tanpa @) dan sandi.

## Hapus akun
Setelan, paling bawah: **Keluar** lalu **Hapus akun saya** (harus mengetik username). Semua akun bisa menghapus akunnya sendiri.
Grup dan komunitas milik akun itu diserahkan ke anggota lain (atau dihapus bila kosong). Saluran milik akun itu ikut terhapus. Owner terakhir tidak bisa menghapus akunnya sampai ada Owner lain.

## Data
- Supabase: akun, kontak, grup, komunitas, saluran, centang, status, sinyal panggilan, file media sementara.
- Database lokal (IndexedDB): riwayat chat, foto/video, riwayat panggilan. Server menghapus pesan setelah penerima menyimpan dan membaca. Ganti HP tanpa cadangan (Setelan, Data lokal, Ekspor) berarti pesan lama hilang.
- Riwayat panggilan bisa dihapus satu per satu atau semuanya.

## Yang sudah diuji
SQL file 1 sampai 4 dijalankan di Postgres lokal kosong (bukan project Supabase-mu): pembuatan 3 Owner dengan hash sandi admin123, centang hitam, penguncian Owner sebelum ganti sandi, hapus akun (grup/komunitas/saluran/pesan), larangan Owner terakhir menghapus diri, dan jalankan ulang. `index.html` lolos cek sintaks.

## Belum diuji / belum ada
- Belum dijalankan di Supabase asli, dan **tampilan belum dicoba di browser/HP** (login Owner, layar ganti sandi, hapus akun, IndexedDB, panggilan WebRTC, Realtime).
- Pembuatan akun langsung di `auth.users` lewat SQL mengikuti format umum Supabase; kalau login Owner gagal, kirim pesan error-nya.
- Belum ada: pembersihan otomatis 24 jam, sistem ban di UI, login dengan ID, pemulihan akun tanpa email.
- Profil terbaca semua pengguna (schema dasar), jadi privasi ID anggota komunitas dijaga aplikasi.
