# GramChat Messenger v1.2.5 — Pembaruan

## Deploy website ke Vercel
- Ekstrak ZIP ini lalu push seluruh isi folder ke GitHub.
- Pastikan `index.html` berada di root repository.
- Vercel: Root Directory `.` dan Framework Preset `Other`.

## Database Supabase
1. Buka project Supabase yang sama dengan konfigurasi di `index.html`.
2. Buka SQL Editor.
3. Jalankan seluruh `DATABASE_INSTALLER.sql` dari root ZIP (salinan yang sama juga ada di `supabase/INSTALL_DATABASE.sql`).
4. Pastikan Authentication → Providers → Email → Confirm email dinonaktifkan agar pendaftaran username tidak menunggu verifikasi email.
5. Jangan menaruh `service_role` key di HTML/repository.

## Akun pemilik GramChat
- Satu-satunya akun Owner adalah `owneraliyaz.id`.
- Setelah database installer selesai, jalankan `supabase/4_GRAMCHAT_V125_OWNERS.sql` satu kali di SQL Editor.
- Script tersebut membuat/memulihkan akun `owneraliyaz.id`, memberi role Owner dan centang hitam, dengan sandi awal `admin123`.
- Login menggunakan username `owneraliyaz.id` dan sandi awal tersebut, lalu segera ganti sandi. Fitur Owner dikunci sampai sandi diganti.
- Script tidak membuat akun Owner `gramchat.id` atau `aliyazgochat.id`, dan tidak menghapus akun lama yang mungkin sudah ada.
- Owner dapat memberi centang merah, hijau, biru, kuning, ungu, hitam, atau mencabut centang dari profil pengguna.

## Menghapus akun gramchat.id yang telanjur ada
Buka Supabase → Authentication → Users, cari akun `gramchat.id`, lalu pilih Delete user. Pastikan akun yang dipilih benar karena penghapusan akun dapat menghapus profil dan data terkait.

## Catatan
- Installer utama tidak menghapus akun, chat, atau file pengguna secara otomatis.
- Perubahan role dan centang dilakukan melalui fungsi database yang memeriksa hak Owner.
