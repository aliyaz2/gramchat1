# GramChat Messenger v1.2.5 — Supabase Production Package

Paket ini menggunakan project Supabase yang sudah dikonfigurasi di `index.html`. Tidak ada fallback database lokal/demo. `localStorage` hanya dipakai untuk preferensi tampilan dan penanda sesi, bukan sebagai database akun/chat.

## Deploy

1. Backup project dan database Supabase terlebih dahulu.
2. Untuk project Supabase yang sudah memiliki tabel dasar GramChat, buka SQL Editor dan jalankan `SUPABASE_UPGRADE_EXISTING.sql` satu kali.
3. Di Supabase → Authentication → Providers / Email, nonaktifkan **Confirm email** jika ingin pendaftaran langsung membuat sesi. Aplikasi login dengan username yang dipetakan ke alamat internal `@users.gramchat.id`; pengguna tidak diminta mengisi email.
4. Pastikan bucket Storage `media` dan Realtime sudah aktif. `schema.sql` berisi baseline tabel, RLS, fungsi, bucket, dan publikasi untuk instalasi baru.
5. Upload isi folder deploy ke Vercel/GitHub Pages. Untuk Vercel, gunakan root directory proyek dan framework preset `Other`.
6. Gunakan HTTPS agar akses mikrofon/kamera dan WebRTC dapat berjalan pada browser yang mendukung.

## Database SQL

- `schema.sql`: baseline instalasi baru. Jangan jalankan ulang secara membabi buta pada database yang sudah aktif; beberapa policy/publication statements memang ditujukan untuk instalasi bersih.
- `SUPABASE_UPGRADE_EXISTING.sql`: migrasi tambahan untuk project yang sudah memiliki schema dasar. Berisi kolom/fitur v1.2.5, normalisasi username, dan penyembunyian riwayat panggilan per pengguna.
- `migration_v1_2_5.sql`, `migration_username_case_fix.sql`, `migration_call_history.sql`: salinan migrasi terpisah untuk audit.

## Keamanan

- Kunci `sb_publishable_...` pada frontend adalah publishable key. Jangan pernah memasukkan `service_role` key ke frontend.
- Akses tabel harus dilindungi RLS. Jangan menonaktifkan RLS untuk mengatasi error.
- Owner/Admin perlu diprovision melalui proses tepercaya di Supabase; jangan menaruh password Owner di HTML atau repository.
- Riwayat panggilan dihapus dari tampilan akun yang meminta penghapusan, tanpa menghapus catatan panggilan milik peserta lain.

## Batas implementasi yang perlu diketahui

Paket ini mengaktifkan koneksi Supabase untuk fitur yang memang sudah ada di kode v1.2.5: akun, profil, kontak, chat pribadi, grup, status, panggilan, pengaturan chat, notifikasi, media, ban, dan riwayat panggilan. Beberapa bagian dalam spesifikasi besar masih belum tersedia sebagai implementasi lengkap di kode saat ini, termasuk sistem komunitas dan saluran penuh, avatar builder, permintaan kontak dua arah, panel lengkap verifikasi/role/audit, backup lintas perangkat, dan cleanup otomatis 24 jam yang aman. Jangan menganggap fitur-fitur tersebut sudah selesai hanya karena file SQL tersedia.

Koneksi live, RLS aktual di project pengguna, Auth settings, bucket, realtime, mikrofon/kamera, dan deployment Vercel tetap harus diuji pada project dan domain pemiliknya. Tidak ada kredensial rahasia yang dapat digunakan untuk melakukan pengujian dari paket frontend ini.


## Versi 1.2.6 — Pembersihan otomatis 24 jam
Lihat `README_AUTOMATIC_CLEANUP.md` dan jalankan `migration_automatic_cleanup_24h.sql`. Deploy Edge Function `supabase/functions/gramchat-purge-expired` dan konfigurasi Cron sesuai panduan tersebut.
