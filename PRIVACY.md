# Kebijakan Privasi Hutatsu

Terakhir diperbarui: 19 Desember 2026.

Dokumen ini menjelaskan data apa yang diproses aplikasi Hutatsu,
untuk apa, dan pilihan apa yang kamu punya. Hutatsu belum dirilis
sebagai rilis stabil; dokumen ini ditulis mengikuti keadaan
aplikasi saat ini dan akan diperbarui bila keadaannya berubah.

> **Kontak privasi belum diisi owner.** Nama pengendali data dan
> alamat kontak privasi belum ditetapkan: **[PERLU DIISI OWNER:
> nama pengendali data + email kontak privasi]**. Sampai kolom itu
> diisi, jangan menganggap dokumen ini sebagai kebijakan privasi
> final untuk rilis publik. Tidak ada alamat email, nama perusahaan,
> atau alamat pos yang dikarang di dokumen ini.

## Akun dan sinkronisasi (Supabase)

Login Hutatsu memakai Supabase. Firebase **bukan** auth Hutatsu dan
tidak dipakai untuk masuk akun.

Bila kamu membuat akun dan masuk, Supabase memproses alamat email
dan kata sandi akunmu (kata sandi dikelola Supabase, tidak disimpan
apa adanya oleh aplikasi) serta data yang kamu sinkronkan
antarperangkat, seperti daftar saya, riwayat tonton/baca, profil,
kategori, grup seri, langganan, notifikasi, dan cadangan. Mode
tamu, profil Anak, dan mode incognito tidak menyinkronkan data
tersebut.

## Data di perangkatmu

Sebagian data tinggal di perangkat ini saja, misalnya unduhan,
cache, pengaturan per profil, rating/catatan/tag pribadi di
halaman Detail, dan statistik/Wrapped yang dihitung lokal.
Menghapus data aplikasi atau mencopot aplikasi menghapus data
lokal itu dari perangkat. Cadangan terenkripsi dilindungi kata
sandi yang kamu buat; kata sandi cadangan tidak disimpan atau
dicatat oleh aplikasi.

## Layanan Firebase (bukan auth)

Hutatsu memakai layanan Google Firebase berikut. Semuanya bukan
login, dan penjelasannya juga tersedia di Pengaturan → Privasi di
dalam aplikasi:

- **Analytics** — nama layar statis (misalnya `/settings`) plus
  data aplikasi/perangkat/sesi otomatis dari Firebase. Judul,
  pencarian, nama/ID akun, dan ID profil tidak dikirim. Ada
  sakelar opt-out di Pengaturan → Privasi; tamu, profil Anak, dan
  incognito selalu mati.
- **Crashlytics** — laporan kerusakan dengan sakelar opt-out
  terpisah di Pengaturan → Privasi. Hanya jenis error dan jejak
  tumpukannya yang dikirim, tanpa pesan bebas, judul, pencarian,
  alamat, atau identitas akun/profil.
- **Remote Config** — feature flag dan kill switch non-personal
  dari Firebase, dengan sakelar opt-out di Pengaturan → Privasi.
  Tanpa parameter dari konsol, aplikasi memakai nilai bawaan
  lokal.
- **Cloud Messaging** — notifikasi siaran, dengan sakelar opt-out
  sendiri di Pengaturan → Privasi. Sakelar ini hanya mengatur
  notifikasi siaran, bukan pengingat episode.
- **App Check** — pemeriksaan keaslian aplikasi dalam mode pantau:
  memverifikasi permintaan berasal dari aplikasi asli, hanya
  mengamati, dan tidak pernah memblokir fitur apa pun.
- **Performance Monitoring** — jejak waktu bernama statis saja
  (startup dan render layar) plus data performa otomatis Firebase,
  dikontrol sakelar opt-out yang sama dengan Analytics.

## Sumber, ekstensi, dan layanan pihak ketiga

Hutatsu menampilkan katalog dan memutar/membaca dari sumber yang
kamu pilih. Server sumber itu melihat permintaanmu (termasuk
alamat IP) seperti situs web mana pun. Ekstensi, add-on, scraper,
dan plugin pihak ketiga adalah kode pihak ketiga: mereka hanya
berjalan bila kamu menyalakannya, dapat melihat judul yang kamu
cari/putar/baca sesuai izinnya, dan dapat menghubungi server
mereka sendiri. Pasang hanya yang kamu percaya; ekstensi
komunitas berlabel belum terverifikasi dan tidak pernah terpasang
otomatis.

Tracker eksternal (misalnya AniList/MyAnimeList) hanya
tersambung bila kamu menghubungkannya sendiri, dan hanya menerima
status yang kamu setujui untuk disinkronkan.

Pemutaran torrent bersifat peer-to-peer: alamat IP kamu terlihat
oleh peer, tracker, dan DHT selama torrent diputar atau diunduh,
dan perangkatmu mengunggah potongan. Hutatsu meminta persetujuan
privasi peer-to-peer dulu sebelum mengaktifkannya.

## Yang tidak dilakukan Hutatsu

- Tidak ada SDK iklan di aplikasi.
- Analitik dan laporan kerusakan tidak menerima judul, pencarian,
  atau identitas akun/profil, seperti dijelaskan di atas.
- Profil Anak, mode incognito, dan tamu menutup jalur analitik,
  sinkronisasi, dan plugin/ekstensi secara fail-closed.

## Pilihan dan hakmu

- Matikan Analytics, laporan kerusakan, Remote Config, dan
  notifikasi siaran kapan saja di Pengaturan → Privasi.
- Putuskan tracker dan ekstensi pihak ketiga kapan saja dari
  pengaturannya masing-masing.
- Hapus data lokal dengan menghapus data aplikasi atau mencopot
  aplikasi dari perangkat.

Penghapusan akun dan data sinkronisasi di server saat ini belum
tersedia sebagai tombol di dalam aplikasi. Jalur permintaan
penghapusan akan dinyatakan di sini bersama kontak privasi owner
di atas sebelum rilis publik; sampai itu terisi, bagian ini adalah
gerbang owner yang belum beres, bukan janji yang sudah berjalan.

## Perubahan dokumen ini

Perubahan penting pada dokumen ini dicatat di `CHANGELOG.md`
bagian Unreleased, dan tanggal "Terakhir diperbarui" di atas
diperbarui bersamanya.
