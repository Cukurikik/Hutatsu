# Persiapan uji perangkat (HP / TV / iOS)

Runbook ini adalah **persiapan** gerbang owner 8.3. Ia tidak mengklaim
perangkat apa pun sudah teruji: sampai checklist di bawah dicatat
lulus berbukti di perangkat fisik, status jujurnya adalah
**belum diuji**. Server-green bukan device-green — suite hijau di
server tidak pernah cukup untuk menyebut aplikasi lulus di HP, TV,
atau iOS. Gerbang mesinnya ada di
`lib/core/platform/device_test_gate.dart` (fail-closed, fakta saja)
dan dijaga `test/core/platform/device_test_gate_test.dart`.

## Artefak yang diuji harus persis

Catat sebelum memasang apa pun; bila satu pun tidak cocok, berhenti
dan jangan uji artefak lain diam-diam:

- **Version code persis** sesuai rencana uji. Bukti dari build lain
  tidak berlaku; ganti artefak = uji ulang dari awal.
- **Satu aplikasi** `com.hutatsu.app`. Aplikasi lama
  paketnya berbeda applicationId sehingga **tidak
  pernah tertimpa** oleh pemasangan Hutatsu. Bila aplikasi lama
  masih ada, uninstall manual lewat dialog sistem (tombol di dalam
  Hutatsu hanya memicu dialog itu), lalu verifikasi ikonnya hilang.
  Target akhir: hanya satu aplikasi di perangkat.
- **APK per ABI terpisah**: pasang tepat satu APK sesuai ABI
  perangkat (`armeabi-v7a` / `arm64-v8a` / `x86_64`), masing-masing
  diverifikasi sendiri sebelum dipasang. x86 32-bit tidak punya
  engine rilis Flutter dan folder `lib/x86/` tidak boleh ada.
  APK universal bukan artefak yang dikirim, jadi hasil ujinya tidak
  membuktikan apa-apa.
- **Signing jujur.** Build debug-signed boleh diuji di perangkat,
  tetapi harus dicatat sebagai debug dan tidak pernah disebut
  rilis. Klaim rilis hanya sah dengan keystore rilis owner
  (Paket 5) dan fingerprint penanda tangan terbukti.

## Prasyarat owner

- Perangkat fisik HP Android, TV Android, dan iPhone/iPad yang akan
  diuji, plus perangkat kedua untuk uji sync dua perangkat.
- Keputusan signing: uji debug dulu, atau keystore rilis owner
  sudah siap + ter-backup untuk uji rilis.
- Akun uji Supabase owner untuk login dan sync (jangan pakai akun
  pribadi utama untuk cek Kids/incognito/NSFW).
- Waktu mencatat bukti per cek: langkah, hasil terlihat, jam.
  Lulus tanpa bukti tidak dihitung.

## Urutan uji aman per perangkat

Kerjakan berurutan; kegagalan di langkah awal menghentikan langkah
berikutnya untuk artefak itu. Catat gagal apa adanya — jangan
mengulang diam-diam sampai lulus lalu mencatat lulus saja.

### HP Android

1. **Satu aplikasi**: pasang APK per ABI sesuai perangkat, verifikasi hanya
   Hutatsu yang ada; aplikasi lama sudah ter-uninstall manual.
2. **Boot ketukan**: matikan jaringan, buka aplikasi; tahap yang
   gagal harus berhenti di ketukan Retry/Lanjutkan. Tidak boleh
   ada timeout yang melanjutkan sendiri. Nyalakan jaringan,
   ketuk Retry, boot selesai.
3. **Player**: putar satu episode/film dari sumber resmi; cek
   play/pause, seek, subtitle, kualitas, dan keluar-masuk
   fullscreen tanpa crash.
4. **Reader**: buka satu chapter manga/novel; cek halaman, arah
   baca, zoom, dan posisi tersimpan sesudah keluar-masuk.
5. **Echo**: putar trek dengan lirik sinkron; lirik tampil dan
   mengikuti posisi. Tanpa sumber lirik, section tidak tampil
   (bukan error).
6. **Ekstensi resmi otomatis**: sumber resmi per-situs muncul
   tanpa pengguna mengisi apa pun (sesudah Ekstensi Terkelola
   live; sebelum itu catat jujur belum live, bukan lulus).
7. **Ekstensi komunitas manual**: pasang satu ekstensi komunitas
   sendiri dari dalam aplikasi; label **belum terverifikasi**
   harus terlihat, dan tidak ada yang terpasang otomatis.
8. **Gate Kids/incognito/NSFW**: profil Kids dan incognito tidak
   melihat konten dewasa/ekstensi sensitif; NSFW tersaring secara
   bawaan dan hanya toggle 18+ eksplisit yang membukanya, tidak
   pernah di Kids/incognito.
9. **Deep link**: buka tautan `hutatsu://open?...` dari aplikasi
   lain; Hutatsu membuka judul yang benar.
10. **Sync dua perangkat**: ubah progres/daftar di HP, verifikasi
    muncul di perangkat kedua dengan akun yang sama.

### TV Android

1. Satu aplikasi + boot ketukan, sama seperti HP.
2. **Player + D-pad**: seluruh alur (beranda, detail, player,
   pause/seek/subtitle) bisa dijalankan hanya dengan remote
   D-pad; fokus selalu terlihat dan tidak pernah hilang.
3. Ekstensi resmi otomatis dan komunitas manual berlabel belum
   terverifikasi, sama seperti HP.
4. Gate Kids/incognito/NSFW di shell TV.
5. **Deep link pairing**: pindai QR `hutatsu://pair?...` dari HP;
   TV terhubung ke akun yang benar.
6. Sync dua perangkat: progres dari HP muncul di TV dan sebaliknya.

### iOS

1. Boot ketukan Retry/Lanjutkan tanpa auto-Continue.
2. Player, reader, dan Echo seperti HP.
3. **Ekstensi jujur tidak tersedia**: iOS tanpa dynamic loading,
   jadi ekstensi DEX tidak jalan; yang diuji adalah label/status
   jujurnya, bukan keberhasilan memasang ekstensi.
4. Gate Kids/incognito/NSFW.
5. Deep link `hutatsu://` dari Safari/aplikasi lain.
6. Sync dua perangkat dengan HP/TV.

## Mencatat hasil

Satu baris per permukaan+cek, status hanya tiga: `belum-diuji`,
`gagal`, `lulus`. Lulus dan gagal wajib berbukti. Hasil untuk
version code lain diarsip, tidak dicampur ke artefak baru. Hasil
ganda untuk cek yang sama membatalkan klaim sampai catatan
dibersihkan jujur — kegagalan tidak boleh dicuci jadi lulus.

| Permukaan | Cek | Status | Version code | Bukti (langkah + hasil + jam) |
|---|---|---|---|---|
| HP | player | belum-diuji | | |
| TV | D-pad | belum-diuji | | |
| iOS | deep link | belum-diuji | | |

Device-green hanya bila setiap cek wajib HP+TV+iOS lulus berbukti
untuk version code yang sama persis dan artefaknya siap uji
menurut gerbang di atas. Satu `gagal` atau satu `belum-diuji`
berarti belum device-green, apa pun kata suite server.

## Rollback / uninstall

- Build uji bermasalah: uninstall Hutatsu dari pengaturan sistem,
  pasang kembali artefak sebelumnya yang tercatat version
  code-nya. Data lokal build uji tidak dijanjikan terbawa turun
  versi; sync cloud adalah jalan pulihnya.
- Aplikasi lama tidak bisa dipulihkan oleh Hutatsu; uninstall
  manual aplikasi lama adalah keputusan owner dan tidak dibatalkan
  runbook ini.
- Jangan menghapus keystore/backup signing saat rollback; tanpa
  kunci yang sama, update berikutnya tidak bisa menimpa instalasi
  yang ada.

## Gerbang owner persis

1. Perangkat fisik HP/TV/iOS + perangkat kedua untuk sync.
2. Keystore rilis + backup + secret signing, atau keputusan uji
   debug-signed yang dicatat jujur bukan rilis.
3. Keputusan Play Store vs APK langsung.
4. Akun uji login/sync dan persetujuan uninstall aplikasi lama.
5. Ekstensi Terkelola live (rantai R2/index) sebelum cek ekstensi
   resmi otomatis bisa lulus; sebelum itu statusnya belum live.
6. Plist iOS/tvOS + APNs + Apple team untuk build iOS rilis.
7. Perintah push/merge final dan version code final urutan merge.

## Yang tidak boleh diklaim

- "Sudah teruji di perangkat" dari suite server, emulator saja,
  atau build dengan version code berbeda.
- "Aplikasi lama tertimpa" — ia hanya hilang lewat uninstall
  manual.
- "Rilis" untuk artefak debug-signed.
- "Universal 4 ABI" — x86 32-bit tidak didukung Flutter rilis;
  artefak yang dikirim adalah APK per ABI terpisah untuk tiga ABI
  yang benar-benar bisa jalan, bukan satu APK universal.
- Ekstensi komunitas sebagai terverifikasi, atau ekstensi resmi
  otomatis sebagai live sebelum rantai R2/index terbukti live.
