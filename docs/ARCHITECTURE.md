# Arsitektur Hutatsu — satu halaman

Flutter (Android/TV/iOS), auth Supabase, Firebase hanya
Crashlytics/Analytics/Remote Config/App Check/Performance.
Logo resmi: H gerbang torii vermilion + play putih di latar krem.

## Lapisan

- `lib/core/` — layanan, model, prefs, playback, ekstensi, sync.
  Core TIDAK mengimpor `lib/features/` di luar composition root
  (`core/boot`, `core/routing`, `core/di`).
- `lib/features/` — layar per domain (player, reader, Echo, auth,
  settings, sources, detail, home, downloads, profiles).
- `lib/l10n/` — ARB 12 bahasa + generated; string baru masuk semua ARB.
- Native: `android/`, `ios/`, `macos/`, `tvos/` (channel kontrak di
  `lib/core/channel_contract/`).

## Ratchet terukur (gate test, pin persis AY75, diukur ulang rotasi RB6 vc23901)

- Import core->features: **105** (`_coreToFeaturesBaseline`).
- Pasangan modul bidirectional: **114** (`_bidirectionalBaseline`).
- God file: 48 berkas di atas ambang, total baseline 103988 baris
  (`test/core/quality/god_file_ratchet_test.dart`).
- Naik = putus import/pasangan/berkas; turun = turunkan baseline di
  commit yang sama. Baseline basi merah, bukan lolos diam-diam.
- Gate: `test/core/quality/architecture_gate_test.dart`,
  `architecture_doc_gate_test.dart` (dokumen ini selaras angka gate).

## Aliran

Boot ketukan Retry/Lanjutkan (tanpa auto-Continue) -> injector
(`lib/core/di/`, composition root) -> shell/Home -> detail ->
player/reader/Echo. Ekstensi bawaan + terkelola menyediakan konten;
fresh-install nol input wajib langsung berisi konten yang bisa
ditonton/dibaca/didengar — suite hijau bukan bukti PASS.

## Batas yang dinyatakan jujur

- Signing Android masih debug sampai gerbang keystore owner;
  jangan buat keystore tanpa perintah owner.
- Varian FOSS tanpa proprietary/Google: belum ada flavor khusus.
- Injector masih mayoritas eager (registerSingleton); lazy per
  domain adalah pekerjaan papan, bukan klaim dokumen ini.
- Anggaran startup/ukuran build nyata: belum terukur di gate.
