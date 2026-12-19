# Runbook Insiden Hutatsu

Dokumen ini adalah panduan tanggap insiden layanan Hutatsu: cara
mendeteksi, memilah (triase), mengomunikasikan, dan memulihkan
gangguan, lalu mencatat pelajarannya. Ia melengkapi halaman status
publik dan monitor yang sudah berjalan; ia tidak menggantikan
keputusan owner dan tidak memberi izin deploy, push, atau perubahan
produksi apa pun. Setiap tindakan yang mengubah produksi tetap
membutuhkan perintah owner.

## Halaman status dan monitor

Halaman status publik: https://hutatsu.betteruptime.com

Monitor yang terpasang pada halaman status tersebut:

| Monitor | Yang dibuktikan sehat |
|---|---|
| Hutatsu Supabase Auth | Endpoint kesehatan Auth Supabase menjawab |
| Hutatsu GitHub Repo | Repositori publik Hutatsu dapat dijangkau |
| Hutatsu Keep-Alive | Worker `hutatsu-keepalive` menjawab `/health` |
| Hutatsu Sync Worker | Worker `hutatsu-sync` menjawab `/health` |
| Hutatsu Extension Index R2 | Worker `hutatsu-assets` menyajikan index ekstensi |
| Hutatsu Web | Situs utama `hutatsu.vercel.app` menjawab |
| Hutatsu Landing | Cermin landing `hutatsu-landing` menjawab |

Catatan jujur: monitor hijau membuktikan pintu yang dimonitor
menjawab, bukan membuktikan seluruh fitur di baliknya sehat.
Sebaliknya satu monitor merah belum tentu berarti aplikasi di
perangkat pengguna rusak: konten lokal dan ekstensi yang sudah
terpasang tetap dapat dipakai saat layanan pendukung terganggu.

## Tingkat keparahan

- **SEV1** — Pengguna tidak bisa masuk (login) atau sinkronisasi
  data rusak/berisiko hilang. Contoh: Auth Supabase mati total,
  Worker sync mengembalikan kesalahan untuk semua permintaan.
- **SEV2** — Satu layanan pendukung mati tetapi aplikasi inti tetap
  berjalan. Contoh: index ekstensi tidak terjangkau (ekstensi
  terpasang tetap jalan, pemasangan baru tertunda), situs utama
  mati sedangkan cermin landing hidup.
- **SEV3** — Gangguan kecil atau kosmetik: satu monitor berkedip
  sesaat, halaman landing lambat, tautan dokumentasi rusak.

## Deteksi

1. Alert monitor masuk ke pemilik akun Better Stack. Catat jam
   (JST), nama monitor, dan pesan alert apa adanya.
2. Buka halaman status dan pastikan monitor mana saja yang merah:
   satu monitor atau beberapa sekaligus membedakan gangguan lokal
   dari gangguan penyedia.
3. Reproduksi dari luar: buka target monitor yang merah dan catat
   kode status serta isi jawaban. Jangan menyimpulkan dari satu
   jaringan saja bila hasilnya meragukan.
4. Tentukan tingkat keparahan (SEV1/SEV2/SEV3) sebelum menyentuh
   apa pun.

## Triase per komponen

### Auth dan database Supabase

Auth hanya Supabase; tidak ada jalur login cadangan lain yang
boleh dihidupkan saat insiden. Bila monitor Auth merah:

1. Periksa apakah proyek Supabase ter-pause. Paket gratis dapat
   ter-pause sesudah masa sepi; Worker `hutatsu-keepalive` ada
   untuk mencegahnya, jadi periksa juga monitor Keep-Alive dan
   log cron Worker tersebut.
2. Bila proyek ter-pause, pemulihan dilakukan owner dari dashboard
   Supabase. Jangan membuat proyek pengganti dan jangan memindahkan
   pengguna ke layanan auth lain di tengah insiden.
3. Bila Auth menjawab tetapi login gagal, bedakan kegagalan
   penyedia email/provider dari kegagalan Auth itu sendiri sebelum
   mengubah konfigurasi apa pun.

### Worker sync (`hutatsu-sync`)

1. `GET /health` membuktikan Worker hidup; kegagalan sinkronisasi
   dengan `/health` hijau berarti masalah di jalur data (token,
   database, atau payload), bukan di pintu Worker.
2. Periksa log Worker untuk pola kesalahan yang sama berulang.
   Jangan mencatat token, isi payload pengguna, atau kredensial
   apa pun ke laporan insiden.
3. Data pengguna yang belum tersinkron tetap berada di perangkat;
   jangan memerintahkan pengguna menghapus data aplikasi sebagai
   langkah pemulihan.

### Index ekstensi (`hutatsu-assets` dan R2)

1. Root Worker menjawab 404 by design; yang sehat adalah index
   JSON ekstensi. Jangan "memperbaiki" 404 root.
2. Index mati berarti pemasangan dan pembaruan ekstensi tertunda,
   bukan ekstensi terpasang berhenti bekerja. Sampaikan perbedaan
   ini ke pengguna agar tidak ada yang memasang ulang aplikasi.
3. Penerbitan index baru adalah tindakan produksi: hanya atas
   perintah owner, dengan hash dan tanda tangan paket terverifikasi.

### Situs web dan landing

1. Situs utama di `hutatsu.vercel.app`; cermin landing
   `hutatsu-landing` adalah cadangan, bukan pengganti permanen.
2. Bila situs utama mati tetapi cermin hidup, arahkan pengumuman
   ke cermin dan halaman status; jangan mengubah DNS atau domain
   di tengah insiden tanpa perintah owner.
3. Halaman unduhan yang mati tidak mengubah APK yang sudah
   terpasang; jangan menjanjikan tautan unduhan alternatif yang
   belum terverifikasi.

### Repositori GitHub

Monitor repo merah biasanya gangguan penyedia atau jaringan, bukan
insiden aplikasi. Tunggu dan verifikasi ulang sebelum mengumumkan
apa pun; jangan memindahkan repositori saat insiden.

## Komunikasi

1. SEV1 dan SEV2 diumumkan di halaman status oleh owner: komponen
   terdampak, dampak ke pengguna dalam bahasa biasa, dan jam
   pembaruan berikutnya. SEV3 cukup dicatat internal.
2. Tulis yang terbukti, bukan dugaan penyebab. "Login sedang
   terganggu, kami memeriksa" lebih jujur daripada menyebut
   penyebab yang belum terverifikasi.
3. Jangan pernah memuat rahasia, token, alamat email pengguna,
   atau data pribadi dalam pengumuman dan laporan insiden.
4. Tutup pengumuman hanya sesudah monitor hijau dan pemeriksaan
   manual dari luar berhasil, bukan hanya karena alert berhenti.

## Pemulihan

1. Pulihkan komponen yang terbukti rusak, satu per satu, mulai
   dari yang dampaknya terbesar (Auth sebelum landing).
2. Setiap perubahan produksi (deploy Worker, publish index,
   perubahan konfigurasi Supabase, DNS) membutuhkan perintah
   owner dan dicatat: apa yang diubah, jam JST, dan cara
   mengembalikannya (rollback).
3. Sesudah pulih, verifikasi dari luar: halaman status hijau,
   target yang tadi merah menjawab benar, dan satu alur pengguna
   nyata (misalnya login atau sinkronisasi) terbukti jalan.

## Postmortem

Untuk setiap SEV1 dan SEV2, tulis catatan singkat sesudah insiden
selesai, tanpa menyalahkan orang:

- Garis waktu: deteksi, pengumuman, pemulihan, penutupan (JST).
- Dampak nyata ke pengguna dan berapa lama.
- Penyebab akar yang terbukti, dibedakan dari dugaan.
- Yang berjalan baik, yang lambat, dan tindak lanjut konkret
  beserta pemiliknya. Tindak lanjut masuk antrean ronde seperti
  pekerjaan lain, bukan janji lisan.
- Perbarui runbook ini bila insiden membuktikan langkah di atas
  salah atau kurang; gate test runbook menjaga bagian wajibnya
  tidak hilang diam-diam.
