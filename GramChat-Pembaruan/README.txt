GRAMCHAT MESSENGER - PAKET PEMBARUAN

ISI PAKET
- index.html: website GramChat. Username admin/bot diarahkan ke owneraliyaz.id.
- GRAMCHAT_DATABASE_INSTALLER.sql: installer database dengan dukungan centang hitam.
- OWNER_SETUP.sql: skrip untuk menetapkan owneraliyaz.id sebagai Owner dengan centang hitam.

PENTING TENTANG KEAMANAN OWNER
Jangan membuat role Owner otomatis hanya berdasarkan username yang diketik di formulir pendaftaran publik.
Jika demikian, orang lain dapat lebih dulu mendaftarkan owneraliyaz.id dan mengambil alih website.
Buat akun owneraliyaz.id hanya melalui proses yang Anda kendalikan, lalu jalankan OWNER_SETUP.sql di SQL Editor.
Jangan pernah memasukkan service_role key ke index.html.

CARA PEMBARUAN DATABASE
1. Backup database Supabase terlebih dahulu.
2. Jika database belum pernah dipasang, jalankan installer sesuai petunjuk proyek.
3. Jika database sudah aktif, jangan menghapus tabel atau data. Jalankan hanya bagian migrasi centang hitam bila installer penuh sebelumnya sudah pernah dijalankan.
4. Setelah akun owneraliyaz.id tersedia, jalankan OWNER_SETUP.sql.

CARA MENGHAPUS AKUN gramchat.id
1. Buka Supabase Dashboard dan pilih proyek GramChat.
2. Masuk Authentication > Users.
3. Cari akun dengan email internal gramchat.id@gramchat.vercel.app.
4. Pastikan itu benar akun yang ingin dihapus, lalu pilih Delete user.
5. Penghapusan akun Auth dapat menghapus profil dan data terkait yang memakai ON DELETE CASCADE. Tindakan ini tidak dapat dibatalkan. File Storage mungkin perlu dibersihkan terpisah.

CATATAN LOGIN
Aplikasi memakai email internal otomatis untuk Supabase Auth, bukan email sungguhan. Akun tersebut tidak bisa menerima email reset password. Jangan mengandalkan fitur reset email untuk akun ini.
