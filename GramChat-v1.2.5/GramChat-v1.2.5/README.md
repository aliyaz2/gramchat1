# GramChat Messenger v1.2.5

Chat Freely, Connect Easily.

## Isi paket
- `index.html` — aplikasi mandiri. Buka langsung di browser (atau taruh di hosting statis seperti Vercel/Netlify/GitHub Pages). **Mode demo lokal.**
- `artefak/gramchat-artefak.html` — versi untuk halaman artefak claude.ai (database bersama, banyak pengguna).
- `sumber/` — mesin (`engine.js`), adaptor (`demo.js`, `live.js`), skrip build, dan UI.
- `tes/` — tes mesin (Node) yang dipakai selama pengembangan.
- ikon, `manifest.webmanifest`, dan `og-image.jpg` untuk logo GramChat.

## Penting: yang BELUM ada
- **`index.html` tidak online.** Data akun dan chat hanya tersimpan di browser tempat kamu membukanya (localStorage). Tidak bisa chat antar perangkat atau antar orang. Ini bukan "online 24 jam".
- **Tidak ada backend Supabase untuk v1.2.5.** `schema.sql` lama sudah tidak sesuai dan tidak disertakan. Komunitas, saluran, permintaan kontak, dan centang belum punya tabel, RLS, atau fungsi di Supabase.
- Password Owner (`admin123`) tertanam di kode mesin. Di mode demo itu tidak apa-apa karena datanya lokal, tetapi untuk produksi harus dibuat lewat backend dan wajib diganti saat login pertama (belum diterapkan).
- Panggilan suara/video belum diuji. Penghapusan pesan otomatis 24 jam, riwayat lokal IndexedDB, backup/restore, sistem ban, login dengan ID, dan pemulihan akun tanpa email belum dibuat.
- Tampilan di HP/browser belum diuji secara menyeluruh. Yang diuji hanya logika mesin lewat Node.

## Akun bawaan
- `owneraliyaz.id` — ID `ALIYAZGRP`, Owner, centang merah, sandi awal `admin123`
- `gramchat.id` — ID `GRAMCHAT`, akun resmi, centang merah
Hanya Owner yang bisa memberi, mengganti, atau mencabut centang (biru, merah, hijau, kuning, ungu).

## Fitur
Chat pribadi dan grup, kontak lewat ID lengkap dengan permintaan terima/tolak, avatar (acak, buat sendiri, unggah dengan crop), komunitas (pengumuman, banyak grup, aturan, tautan undangan), status, saluran (admin lewat tautan sekali pakai, pemilik tidak bisa melihat pengikut, pengikut melihat teman yang ikut), tema biru-hitam.

## Menjalankan tes
```
node tes/demo_test.js        # alur dasar di mode demo
```
Tes `t4`–`t10` memakai harness basis data tiruan yang tidak ikut disertakan; hasil terakhir: t4=23, t5=17, t6=27, t7=86, t8=8, t9=7, t10=2 pemeriksaan lulus.

## Membangun ulang
```
python3 sumber/build_demo.py sumber/ui-v1.2.5.html index.html
```
(jalankan dari folder yang berisi `sumber/`; skrip membaca `src/engine.js` dan `src/demo.js`, jadi salin dulu ke folder `src/`).
