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
- Setelah file 4, jalankan `supabase/5_OWNER_PERMISSIONS_FIX.sql` satu kali. File ini memastikan `owneraliyaz.id` menjadi pemilik grup Global dan mereset sandi `gramchat.id` menjadi `admin123` (akun biasa, bukan Owner).
- Jangan jalankan ulang file 4 setelah sandi Owner diganti karena file 4 akan mengatur ulang sandi Owner ke `admin123`.
- Owner dapat memberi centang warna preset atau memilih warna bebas melalui pemilih warna di profil, lalu mencabut centang kapan saja. Owner juga dapat menghapus akun pengguna non-Owner dari profilnya.

Akun `gramchat.id` tidak dihapus. File 5 hanya mereset sandinya menjadi `admin123` agar bisa masuk kembali.

## Catatan
- Installer utama tidak menghapus akun, chat, atau file pengguna secara otomatis.
- Perubahan role dan centang dilakukan melalui fungsi database yang memeriksa hak Owner.

Warna centang dapat dipilih bebas melalui pemilih warna pada profil pengguna. Owner dapat mencabut centang. Owner juga dapat menghapus akun pengguna non-Owner melalui profil. Jangan jalankan ulang file 4 setelah Owner mengganti sandi karena file 4 mengatur ulang sandi awal Owner; untuk perbaikan selanjutnya gunakan file 5.
