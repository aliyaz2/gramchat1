# GramChat Messenger v1.2.5 - Supabase Rebuild

## Deploy website ke Vercel
- Upload/push isi ZIP ini ke repository GitHub.
- Pastikan `index.html` berada di root repository.
- Vercel > Settings > Build and Deployment > Root Directory: `.` (root).
- Framework Preset: Other. Build Command dan Output Directory dapat dikosongkan untuk situs HTML statis.

## Hubungkan Supabase
`index.html` sudah menggunakan project URL dan publishable key yang diberikan.

## WAJIB: siapkan database
Perbaikan frontend saja tidak dapat membuat fungsi database di Supabase.
1. Buka Supabase Dashboard untuk project yang URL-nya sama dengan konfigurasi `index.html`.
2. Buka SQL Editor.
3. Jalankan SELURUH isi `supabase/INSTALL_DATABASE.sql` satu kali.
4. File tersebut menjalankan schema dasar, upgrade, dan fitur v1.2.5 berurutan, lalu membuat RPC `public.username_available(text)` dan meminta PostgREST memuat ulang schema.
5. Tes:
   `select public.username_available('tesusername123'::text);`
   Hasil `true` atau `false` menandakan RPC sudah ditemukan.

Jika database sudah pernah dipakai dan berisi data, jangan reset/drop database. Installer menggunakan banyak perintah `IF NOT EXISTS` dan `CREATE OR REPLACE`, tetapi tetap tinjau error SQL jika ada dan kirim error pertama bila gagal.

## Akun Owner
`supabase/4_GRAMCHAT_V125_OWNERS.sql` tetap terpisah dan tidak otomatis dijalankan oleh INSTALL_DATABASE.sql karena file tersebut mengatur ulang sandi awal tiga akun Owner menjadi `admin123`. Jalankan hanya jika memang ingin menerapkan pengaturan akun Owner tersebut. Setelah masuk, segera ganti sandi.

## Catatan
- Jangan pernah menaruh `service_role` key di frontend atau repository.
- Publishable key memang untuk frontend; keamanan data tetap bergantung pada RLS dan policy database.
