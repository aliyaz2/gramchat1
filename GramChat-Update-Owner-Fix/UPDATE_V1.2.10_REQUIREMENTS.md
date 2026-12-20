# GramChat Messenger — Rencana pembaruan v1.2.10

Paket ini mempertahankan proyek GramChat yang ada. Dokumen ini mencatat ruang lingkup pembaruan yang diminta; dokumen ini BUKAN bukti bahwa fitur-fitur baru telah selesai diimplementasikan atau diuji.

## Fitur yang diminta
- Komunitas bergaya Discord: pengumuman, beberapa grup, ruang suara/video, dan tampilan komunitas terpisah.
- Grup dapat dibuat semua pengguna dan mendukung panggilan suara/video.
- Saluran publik/privat, pencarian, mengikuti, posting teks/media/pesan suara/stiker/polling/dokumen, reaksi, tautan admin sekali pakai, dan trending.
- Status serta pesan suara.
- Owner dapat memberi dan mencabut centang warna pada profil pengguna, grup, komunitas, dan saluran.
- Semua hak istimewa harus diperiksa di sisi server melalui Supabase RLS/RPC; jangan mengandalkan pemeriksaan UI.

## Catatan teknis penting: panggilan gratis
Tidak ada layanan gratis yang dapat menjamin jumlah peserta tanpa batas. WebRTC mesh tanpa server SFU dapat menghindari biaya server media, tetapi beban jaringan dan perangkat meningkat tajam saat peserta bertambah. Panggilan banyak peserta yang stabil biasanya membutuhkan SFU dan bandwidth/server. Karena itu, jangan menjanjikan peserta tak terbatas; implementasi harus membatasi atau menguji kapasitas nyata.

## Status paket
Sumber aplikasi dan migrasi Supabase dari paket sebelumnya disertakan apa adanya. Fitur-fitur di atas masih memerlukan implementasi dan pengujian tambahan sebelum paket ini layak disebut rilis v1.2.10 produksi. Jangan jalankan ulang skrip setup Owner yang mereset sandi setelah sandi Owner diganti.
