# Rencana Merge Akhir 8.2 — Persiapan (branch parallel/box7)

Disusun 19 Desember 2026 JST di hutatsu-box7 sebagai persiapan saja.
Merge gelombang sesungguhnya tetap di box4 pusat merge (branch
`merge/18des`); dokumen ini tidak mengubah branch merge mana pun.

Basis merge terakhir: box4 `1acbd3956` vc23744, Analyze bersih,
suite penuh 9.622/0/3 (merge gelombang 2, tujuh stack PASS).
Stack di bawah adalah PASS sesudah basis itu yang belum ter-merge.

## Inventaris stack PASS belum merge

| Urutan | Stack (branch) | Head PASS | vc head | Suite head | Caveat syarat merge |
|---|---|---|---|---|---|
| 1 | box7 plugin keamanan/poster/rating/katalog P13 + Ekstensi 7.1/7.2 + rencana 8.2 (`parallel/box7`) | `8e02e13f` + commit rencana ini | 23740→23741 | 8.453/0/3 | Katalog P13 disatukan dengan UI katalog box1 (langkah 4) |
| 2 | box6 notifikasi/TTS/kamus/mode baca + capability gate 3.2 + kuota 3.3 (`parallel/box6`) | `3b6b910e` | 23740 | 8.565/0/3 | Capability gate sesudah executor 3.1 (sudah merge gelombang 2 via box7) |
| 3 | daytona2 P1 subtitle/P2 skip/EQ + install manager 2.1 + uninstall 2.3 (`parallel/daytona2`) | `e245cf5c` | 23740 | modul 288/288 | PASS BERSYARAT: analyze `settings_screen` + suite penuh wajib mesin ≥8 GiB (OOM terbukti 2 GiB); seam eksekusi entrySha256 sudah merge gelombang 2 sebelum wiring install ini |
| 4 | box1 aksesibilitas/backup/UI katalog + index resmi v2 1.1 (`parallel/box1`) | `7eaaedfb` | 23734 | 8.030/0/3 | Parser index v2 harus merge sebelum republish live (tenggat 2027-01-17 UTC); UI katalog disatukan sesudah katalog P13 box7 |
| 5 | plum rekomendasi + adapter Aniyomi 5.1 + adapter CloudStream 5.2 (branch tercatat `parallel/box6` di plum) | `f6b892d0` | 23731 | 8.301/0/3 | Nama branch plum sama dengan boxd box6 — bundle wajib dibedakan nama stack, jangan tertukar; adapter katalog sesudah katalog inti langkah 1+4 |
| 6 | Daytona box3 katalog ekstensi/observability 8.1 + R2.1/R2.2/R2.3 loader DEX/R2.4 (`parallel/box3`) | `5bfd5e06` | 23734 | 8.216/0/3 | Compile Android Kotlin loader DEX wajib saat merge (belum terverifikasi, Daytona tanpa Android SDK); R2 publish/deploy belum live, butuh kredensial server + kunci CI; entrySha256 index 1.1 (langkah 4) sebelum publish live |
| 7 | yuzu lirik Echo + Sync (`parallel/box2`) | `a4da7900` | 23717 | 8.005/0/3 | — |

Belum PASS, tidak masuk urutan: box5 Detail offline (fixer berjalan),
box1 self-heal (berjalan), yuzu komunitas (berjalan). Daytona3 Player v2:
merge gelombang 2 mencatat `659cd003` ter-merge, ledger mencatat
checkpoint `49c6e8cd` tree kotor — verifikasi ulang sebelum merge apa pun
dari daytona3, jangan asumsikan bersih.

Dependensi lama yang wajib dihormati bila stack terkait muncul lagi:
F1 sebelum funnel; R77/R78 sebelum R79 panel; seam eksekusi sebelum
sideload/update wiring (keduanya sudah merge gelombang 2 — verifikasi
tidak regresi, bukan merge ulang).

## Checklist verifikasi merge akhir (di box4)

- [ ] Persetujuan owner dalam kata biasa untuk memproses bundle stack
      di atas (gerbang sistem bundle; jangan bypass bila ditolak).
- [ ] Bundle per stack: nama stack + head + sha256 dicatat; plum dan
      boxd box6 dibedakan eksplisit.
- [ ] Merge berurutan sesuai tabel; version code final naik 1 tiap
      merge dari vc23744, dicatat sebelum→sesudah per merge.
- [ ] Test modul terdampak hijau sesudah tiap merge (pola hemat);
      suite penuh hanya sekali di akhir gelombang.
- [ ] Analyze penuh bersih di akhir; khusus stack daytona2 analyze
      `settings_screen` di mesin ≥8 GiB.
- [ ] Compile Android sungguhan (god-file native + Kotlin loader DEX
      R2.3) di mesin ≥8 GiB; server-green bukan device-green.
- [ ] Nol test dihapus/dilemahkan, nol `// ignore` baru; konflik union
      (capability, entrySha256, fixture) diperbaiki di akar.
- [ ] Changelog Unreleased digabung tanpa menimpa history; entri siap
      tempel ada di laporan EKSTENSI-MERGE-AKHIR-8-2.md.
- [ ] Republish index v2 live hanya sesudah parser merge + verifikasi;
      sebelum 2027-01-17 UTC.
- [ ] Push GitHub hanya saat owner bilang; tanpa `dart format`.
- [ ] Uji perangkat HP/TV fisik (8.3) sesudah merge akhir — gerbang owner.

## Review adversarial atas rencana ini

- Urutan katalog: P13 box7 sebelum UI box1 mencegah UI menempel ke
  kontrak katalog lama; adapter plum sesudah keduanya mencegah parser
  katalog ketiga lahir sebelum kontrak final.
- Risiko terbesar bukan konflik teks, melainkan union semantik
  (capability/entrySha256) seperti 27 gagal integrasi gelombang 2 —
  karena itu test modul tiap merge tidak boleh dilewati demi cepat.
- Stack daytona2 dan box3 adalah satu-satunya PASS bersyarat; keduanya
  punya syarat mesin/compile eksplisit di checklist, bukan catatan kaki.
- Rencana ini tidak mengklaim stack berjalan (box5/box1/yuzu) PASS dan
  tidak mengambil bundle stack lain dari box7.
