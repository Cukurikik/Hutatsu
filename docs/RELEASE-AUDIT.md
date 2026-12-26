# Audit rilis akhir Hutatsu

Runbook gerbang terakhir sebelum rilis stabil. Validatornya
`lib/core/platform/final_release_gate.dart` (fail-closed, fakta saja,
tanpa nilai secret). Rilis stabil hanya boleh disebut bila verdict
nol pemblokir untuk artefak persis yang akan diterbitkan.

## Keadaan jujur saat audit ditulis

Belum siap rilis stabil. Pemblokir yang terbukti dari repo/mesin:
keystore owner + secret signing belum ada (Paket 5 persiapan saja),
perangkat belum teruji (server-green bukan device-green), cutover
platform belum beres, `CHANGELOG.md` + `PRIVACY.md` sudah di repo
(Unreleased teratas + riwayat utuh; seksi rilis bertanggal penuh
dan kontak privasi owner masih gerbang),
kanal rilis (Play Store vs APK langsung) belum diputuskan, dan
push/merge
final menunggu perintah owner. Debug-signed bukan rilis.

Seluruh `uses:` workflow (56 titik, 8 action) sudah pin SHA commit
penuh terverifikasi dari repo resmi masing-masing, dijaga test
`final_release_gate_test.dart` yang gagal bila ada tag/branch/SHA
pendek kembali masuk. Pin SHA bukan bukti workflow pernah jalan
hijau di GitHub — itu tetap butuh run nyata sesudah push owner.

## Checklist artefak persis

1. Version code artefak = rencana final urutan merge; version name =
   SemVer rilis yang diputuskan (usulan 2.4.0), bukan build internal.
2. Satu aplikasi `com.hutatsu.app`, APK per ABI terpisah
   (armeabi-v7a, arm64-v8a, x86_64), masing-masing diverifikasi
   sendiri. Folder x86 32-bit absen.
3. Signing kunci owner terbukti: fingerprint penanda tangan APK cocok
   sertifikat alias keystore owner dan bukan `CN=Android Debug`;
   `HUTATSU_REQUIRE_RELEASE_SIGNING=1` aktif di jalur rilis.
4. Suite penuh + Analyze hijau pada head artefak yang sama persis,
   gate jejak lama hijau, nol test dilemahkan untuk hijau.
5. Device-green untuk version code yang sama (lihat DEVICE-TEST.md);
   hasil build lama tidak berlaku.
6. Cutover platform bersih (lihat PLATFORM-CUTOVER.md): login tetap
   Supabase, Firebase bukan auth, Ekstensi Terkelola tidak diklaim
   live sebelum rantai R2 + index bertanda tangan segar.
7. `CHANGELOG.md` di repo: seksi rilis bertanggal di atas, Unreleased
   baru kosong di atasnya, riwayat lama utuh tidak dihapus/ditulis
   ulang. Kategori kosong tidak ditampilkan.
8. Semua `uses:` di seluruh workflow pin SHA penuh 40 karakter
   (commit, bukan tag/branch), dengan komentar versi rilis di
   belakangnya. SHA diverifikasi dari repo resmi action-nya
   (`git ls-remote` tag rilis, deref `^{}` untuk tag beranotasi)
   sebelum dipin; memperbarui pin berarti memverifikasi ulang
   dengan cara yang sama atau lewat PR Dependabot `github-actions`
   yang direview manual — tidak pernah menebak/mengarang SHA.
9. Nol secret terlacak git (keystore, `key.properties`, `.env`,
   `google-services.json` di luar git); izin sensitif manifest
   (kamera, mikrofon, lokasi, install packages) terdeklarasi
   alasannya untuk kanal rilis yang dipilih.
10. Klaim publik README/store terverifikasi terhadap artefak ini:
    fitur, platform, dan angka yang belum terbukti tidak diklaim.
11. Artefak rilis sebelumnya dipertahankan untuk rollback; urutan
    rollback tertulis sebelum publish, bukan sesudah insiden.
12. Push, merge final, tag, dan publish hanya atas perintah owner
    eksplisit yang menyebut rilis ini.

## Klaim terlarang

- Menyebut debug-signed sebagai rilis, atau suite server hijau
  sebagai bukti perangkat lulus.
- Menyebut universal 4 ABI: x86 32-bit tidak punya engine rilis
  Flutter; artefak jujurnya adalah APK per ABI terpisah untuk
  3 ABI di atas.
- Menyebut Ekstensi Terkelola live, cutover selesai, atau changelog
  terbit sebelum faktanya terbukti di artefak/repo.
- Publish dari head yang belum suite penuh + Analyze hijau, atau
  memakai bukti hijau dari head/version code lain.

## Rollback

Bila rilis bermasalah: hentikan distribusi artefak baru, arahkan
kembali ke artefak sebelumnya yang dipertahankan, catat version code
bermasalah di changelog sebagai seksi koreksi (riwayat tidak
dihapus), dan jangan menerbitkan ulang version code yang sama —
perbaikan selalu version code lebih tinggi dengan signing owner yang
sama.
