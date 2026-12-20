# Audit sumber danmaku — keputusan provider pertama

Keadaan jujur hari ini: overlay, toggle, dan wiring provider
danmaku sudah dibangun fail-closed (opt-in default OFF, gate
Anak/incognito/identitas/NSFW sebelum panggilan provider), tetapi
**registry provider produksi masih kosong**. Belum ada sumber
komentar nyata yang terbukti layak, jadi overlay tetap kosong
walau opt-in menyala. Dokumen ini mencatat audit kandidatnya dan
syarat yang dikunci gerbang `danmaku_source_gate.dart` sebelum
provider pertama boleh didaftarkan.

## Kandidat yang diaudit

| Kandidat | Temuan | Verdict |
|---|---|---|
| Endpoint web platform video besar (mis. Bilibili) | Tidak ada API danmaku publik resmi untuk pihak ketiga. Endpoint web tak terdokumentasi, butuh tanda tangan anti-bot dan kena risk-control; perjanjian developer melarang pengumpulan otomatis tanpa izin tertulis. | Tidak layak |
| DanDanPlay API | API danmaku terdokumentasi di komunitas dan memang dirancang untuk player pihak ketiga, tetapi wajib appId/secret bertanda tangan per permintaan. Secret tidak boleh tertanam di aplikasi (enkripsi di klien tetap bisa diekstrak), jadi butuh proxy server milik kita yang memegang secret. Ketentuan resmi penyedia belum terverifikasi dari sumber resmi dalam audit ini, rate limit resmi belum tercatat, dan owner belum menyetujui sumber ini. | Bersyarat — belum layak hari ini |
| Aggregator self-hosted (mis. danmu_api) | Mengambil danmaku dari platform upstream, jadi masalah ToS upstream ikut terbawa; lisensinya copyleft kuat (AGPL-3.0) yang tidak cocok untuk layanan produksi Hutatsu. | Tidak layak |
| Berkas danmaku milik user (impor lokal) | Hak atas berkas adalah urusan user dan berkas tidak meninggalkan perangkat. Parser lokal fail-closed (XML/JSON, cap byte/entri/item/teks, sanitasi, filter kata, tolak DOCTYPE/ENTITY), gate pengakuan hak per impor, dan store sesi saja sudah dibangun; wiring UI picker + overlay ada di seam box1 yang belum ter-merge ke branch ini. | Bersyarat — parser siap, belum terdaftar sebagai provider |
| Komunitas Hutatsu sendiri | Kita yang memegang ketentuan dan moderasi, tetapi rencana moderasi, penanganan abuse, dan keamanan Anak belum siap; komentar user-generated tanpa itu tidak boleh tampil. | Bersyarat — butuh rencana moderasi |

Tidak ada konten danmaku nyata yang diunduh atau dijalankan dalam
audit ini, dan tidak ada endpoint/kredensial yang dikarang.

## Syarat provider pertama (dikunci gerbang fail-closed)

Provider hanya boleh didaftarkan ke registry produksi bila
`evaluateDanmakuSource` mengembalikan nol pemblokir:

1. API publik terdokumentasi resmi; bukan scraping, bukan endpoint
   tak terdokumentasi, bukan meniru tanda tangan anti-bot.
2. Ketentuan layanan/lisensi mengizinkan penampilan di aplikasi
   pihak ketiga, diverifikasi dari dokumen resmi penyedia.
3. Kredensial tidak pernah tertanam di aplikasi: tanpa kredensial,
   kredensial milik user sendiri, atau secret di proxy server
   milik kita yang sudah live.
4. Privasi: nol identitas user/profil/akun ke provider; hanya
   identitas episode yang sedang diputar.
5. Gate sebelum panggilan: opt-in default OFF, Anak/incognito/
   identitas belum termuat berarti nol panggilan, judul belum
   terbukti aman butuh toggle 18+.
6. Rate limit diketahui dan dihormati (backoff, berhenti saat
   429, tanpa rotasi identitas untuk menghindari limit).
7. Teks disanitasi + dibatasi cap, filter kata tersedia, atribusi
   ditampilkan bila lisensi mewajibkan.
8. Kegagalan sumber berarti overlay kosong — tidak pernah
   komentar sintetis.
9. Persetujuan owner eksplisit untuk sumber tersebut.

## Klaim terlarang

Selama registry kosong, jangan klaim danmaku nyata sudah tampil,
jangan sebut sumber mana pun sebagai provider Hutatsu, dan jangan
tampilkan komentar contoh/sintetis seolah komentar pengguna.

## Langkah berikutnya yang jujur

Pilih satu jalur bersyarat dan buktikan syaratnya: (a) DanDanPlay
dengan registrasi owner + verifikasi ketentuan resmi + proxy
server pemegang secret, (b) impor berkas lokal milik user, atau
(c) komunitas sendiri sesudah rencana moderasi siap. Sampai salah
satunya nol pemblokir, registry tetap kosong dan itu disengaja.
