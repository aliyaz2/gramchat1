# GramChat v1.2.6 — Otomatisasi pembersihan 24 jam

Pembaruan ini mempertahankan akun dan tabel utama yang sudah ada. Pembersihan server tidak menghapus akun, profil, kontak, grup, komunitas, atau autentikasi.

## Yang diubah
- Pesan baru otomatis memiliki batas server 24 jam.
- Riwayat chat dan media disimpan di IndexedDB; media yang berhasil diunduh disimpan sebagai Blob lokal agar tetap bisa dibuka setelah salinan Storage dihapus.
- Aplikasi menulis tanda `local_saved_at` hanya setelah pesan dan media berhasil disimpan di perangkat.
- Riwayat telepon/video call disimpan di IndexedDB dan membuat tanda penyimpanan lokal per peserta.
- Tombol hapus satu / hapus semua riwayat panggilan menghapus salinan lokal akun yang menekan tombol dan membuat penanda sinkronisasi di Supabase. Catatan peserta lain tidak dihapus.
- Edge Function membersihkan pesan, panggilan, status, dan objek Storage yang sudah memenuhi batas waktu dan syarat tanda penyimpanan.

## 1. Jalankan migrasi SQL
Buka Supabase Dashboard → SQL Editor, lalu jalankan `migration_automatic_cleanup_24h.sql`.
Migrasi bersifat additive dan tidak menghapus data akun.

## 2. Deploy Edge Function
Pasang Supabase CLI, login, lalu dari folder proyek jalankan:

```bash
supabase functions deploy gramchat-purge-expired
```

Atur secrets pada project Supabase (jangan masukkan service role key ke `index.html` atau GitHub):

```bash
supabase secrets set SUPABASE_URL="https://PROJECT_REF.supabase.co"
supabase secrets set SUPABASE_SERVICE_ROLE_KEY="SERVICE_ROLE_KEY"
supabase secrets set CRON_SECRET="BUAT_SECRET_ACAK_PANJANG"
```

Gunakan URL project dan service role key hanya di server/Edge Function. Jangan pernah menaruh service role key di frontend.

## 3. Jadwalkan otomatis setiap 10 menit
Setelah Edge Function berhasil dideploy dan secrets terpasang, buat dua Vault secrets melalui SQL Editor. Ganti URL project dan secret dengan nilai yang sama seperti konfigurasi Edge Function:

```sql
select vault.create_secret(
  'https://PROJECT_REF.supabase.co/functions/v1/gramchat-purge-expired',
  'gramchat_purge_url'
);
select vault.create_secret(
  'GANTI_DENGAN_CRON_SECRET_YANG_SAMA',
  'gramchat_purge_secret'
);
```

Lalu aktifkan extension dan jadwalkan:

```sql
create extension if not exists pg_cron;
create extension if not exists pg_net;
create extension if not exists supabase_vault;

select cron.schedule(
  'gramchat-purge-expired-every-10-minutes',
  '*/10 * * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'gramchat_purge_url' limit 1),
    headers := jsonb_build_object(
      'Content-Type','application/json',
      'x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name = 'gramchat_purge_secret' limit 1)
    ),
    body := '{}'::jsonb
  );
  $$
);
```

Jika nama job sudah ada, hapus job lama dahulu:
```sql
select cron.unschedule('gramchat-purge-expired-every-10-minutes');
```
Kemudian jalankan kembali `cron.schedule`.

## Catatan penting tentang sinkronisasi
- Pembersihan pesan dan panggilan menunggu tanda lokal dari semua peserta yang relevan. Jika perangkat penerima offline atau media gagal diunduh, data server tetap ditahan agar tidak hilang sebelum tersimpan.
- Karena itu, "24 jam" adalah batas paling awal untuk penghapusan server, bukan penghapusan paksa ketika penerima belum menyimpan salinan.
- IndexedDB berada di perangkat/browser yang sama. Riwayat lokal tidak otomatis ikut pindah ke perangkat baru; gunakan backup/restore jika ingin memindahkannya.
- Penghapusan manual satu riwayat panggilan tidak menghapus catatan peserta lain. Penanda penghapusan disimpan agar riwayat tidak muncul kembali saat sinkronisasi.
- Backup browser, unduhan pengguna, atau salinan di luar kendali GramChat tidak dapat dihapus oleh aplikasi.
