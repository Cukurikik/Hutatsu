# Hutatsu

**Lacak. Cari. Sinkronkan. Atur.**

Hutatsu adalah aplikasi sumber terbuka untuk anime, film, serial, manga, dan light novel dalam satu tempat. Dibangun dengan Flutter untuk Android, Android TV, iOS, dan tvOS, dengan antarmuka TV yang dirancang khusus untuk remote, bukan layar sentuh.

Hutatsu adalah alat pelacakan dan pengelolaan. Hutatsu tidak menghosting, menyediakan, mendistribusikan, atau memelihara konten streaming maupun ekstensi. Pengguna bertanggung jawab penuh atas layanan pihak ketiga dan ekstensi yang mereka pilih, serta wajib mematuhi hukum dan hak kekayaan intelektual yang berlaku.

## Tiga mode, satu perpustakaan

- **Streaming** — jelajahi dan tonton anime, film, dan serial dengan pemutar bawaan yang mendukung subtitle, pilihan kualitas, dan pemutar eksternal.
- **Manga** — baca manga dengan pembaca yang nyaman, pilihan arah baca, dan penanda halaman.
- **Novel** — baca light novel dengan tampilan teks yang bisa disesuaikan.

Setiap mode punya sumber dan pembaca atau pemutarnya sendiri, tetapi daftar, progres, dan riwayatmu tetap menyatu dalam satu perpustakaan pribadi.

## Fitur utama

- **Pelacakan dan sinkronisasi** — hubungkan akun tracker seperti AniList, MyAnimeList, Simkl, dan MangaBaka agar progres menonton dan membaca tersinkron antarperangkat.
- **Penemuan konten** — beranda kurasi, pencarian, jadwal rilis, dan halaman detail lengkap dengan pemeran, rekomendasi, dan trailer.
- **Pemutar video** — kontrol lengkap, lompat intro dan outro, subtitle yang bisa digeser waktunya, dan dukungan cast.
- **Pembaca manga dan novel** — mode halaman dan gulir, zoom, terjemahan halaman, dan baca-keras untuk novel.
- **Unduhan** — unduh episode dan bab untuk ditonton dan dibaca luring, lengkap dengan pengelolaan antrean.
- **Watch Together** — tonton bersama teman dari jarak jauh dengan pemutaran yang tersinkron.
- **Ekstensi dan provider** — dukungan ekosistem ekstensi dan sumber pihak ketiga yang luas, dikelola langsung dari dalam aplikasi.
- **Android TV** — antarmuka layar besar dengan navigasi remote yang cepat dan konsisten di semua layar.
- **Personalisasi** — tema, aksen warna, mode gelap pekat, dan tata letak yang menyesuaikan selera.

## Keunggulan Hutatsu

Hutatsu membawa identitasnya sendiri secara utuh: satu aplikasi, satu nama, satu logo bulan sabit dan katana dengan latar transparan, dan satu ikon peluncur di layar utama. Antarmukanya memakai aksen merah muda, hero sinematik, kartu konten yang ringkas, dan dock navigasi kaca lima tab yang melayang di atas konten.

Di balik layar, Hutatsu dibangun di atas fondasi yang rapi dan teruji:

- **Boot yang cepat dan jujur** — tahapan awal berjalan paralel dengan indikator progres yang jelas, dan tombol coba lagi yang terpadu bila ada tahap yang gagal.
- **Navigasi bertipe** — setiap perpindahan layar terdefinisi jelas beserta argumennya, sehingga kesalahan rute tertangkap sebelum aplikasi dirilis.
- **Fondasi asinkron yang aman** — antrean serial untuk pekerjaan berurutan, penjaga hasil terbaru agar respons basi tidak menimpa tampilan, dan dedup permintaan agar permintaan yang sama tidak dikirim berulang.
- **Cache, waktu, dan platform yang konsisten** — cache memori dengan kebijakan eksplisit per kebutuhan, sumber waktu tunggal yang bisa diuji, dan seam platform tunggal untuk keputusan Android dan iOS.
- **Siklus hidup resource yang tertib** — langganan, timer, dan listener dikelola dalam scope kepemilikan yang jelas, dilepas dalam urutan yang sama seperti semula, tanpa kebocoran diam-diam.
- **Tombol remote TV yang terklasifikasi** — tombol OK, kembali, dan arah dikenali secara seragam di seluruh antarmuka TV, dengan perilaku tiap layar tetap persis seperti dirancang.
- **Serialisasi yang terverifikasi** — model data dihasilkan dari definisi tunggal dan dibuktikan setara byte demi byte dengan format tersimpan, sehingga data lama tetap terbaca.
- **Observabilitas yang menjaga privasi** — pencatatan layar dan breadcrumb hanya memakai nama dan kategori yang sudah disetujui; tidak ada data pengguna yang ikut terkirim.
- **Penanganan error terpusat** — semua jalur error melewati satu fasad pelaporan yang konsisten, tanpa mengubah tujuan laporannya.

## Kualitas

Hutatsu dijaga oleh rangkaian pengujian otomatis yang besar: **5.982 pengujian lolos, 0 gagal**, dan analisis statis bersih tanpa satu pun temuan. Setiap perubahan diverifikasi penuh di server sebelum diterima, dan tampilan akhir di perangkat diperiksa langsung oleh pemilik proyek.

## Platform

Hutatsu tersedia untuk Android dan Android TV, serta iOS dan tvOS. Di iOS, ekstensi yang membutuhkan plugin native tidak dapat dimuat karena batasan platform, tetapi sumber JavaScript bawaan Hutatsu, pemutar, unduhan, dan tracker tetap berjalan.

## Lisensi

Hutatsu adalah perangkat lunak bebas dan sumber terbuka di bawah lisensi GNU GPL-3.0. Ketentuan lengkapnya ada di berkas LICENSE yang disertakan, dan atribusi pihak ketiga tercantum di berkas NOTICE.md.

Dibuat dengan sepenuh hati untuk penggemar anime, film, dan manga.
