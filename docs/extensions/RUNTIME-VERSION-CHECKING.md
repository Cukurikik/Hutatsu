# Runtime Version Checking — Extension APK Sekunder

Pemeriksaan kompatibilitas versi API extension APK sekunder
(Model B, AIDL/Binder) agar extension lama/baru tidak pernah
di-bind secara diam-diam dan pengguna selalu melihat alasannya.

## Satu sumber rentang versi

`HutatsuExtensionApi` (Kotlin,
`android/app/src/main/kotlin/com/hutatsu/app/extension/`) adalah
satu-satunya sumber:

- `MIN_SUPPORTED_API_VERSION = 1`
- `MAX_SUPPORTED_API_VERSION = 1`
- metadata manifest: `hutatsu.extension.api_version`

Discovery (`HutatsuExtensionDiscovery`), klien bind
(`SecondaryExtensionClient`), bridge MethodChannel, channel IPC,
dan `HutatsuExtensionIpcClient` semuanya menilai lewat
`HutatsuExtensionApi.evaluate(...)`. Jangan menduplikasi konstanta
MIN/MAX di tempat lain. Cerminan Dart
(`SecondaryExtensionApi` di
`lib/core/extensions/secondary_extension_client.dart`) hanya untuk
payload lama tanpa `compatibilityStatus`; penilaian otoritatif
tetap native sebelum bind.

## Status

| Status | Arti | Bind |
|---|---|---|
| `compatible` | `MIN <= apiVersion <= MAX` | boleh |
| `tooOld` | `apiVersion < MIN` (0) | ditolak, perbarui extension |
| `tooNew` | `apiVersion > MAX` (≥2) | ditolak, perbarui Hutatsu |
| `invalid` | metadata hilang/rusak/negatif/non-bilangan | ditolak, pasang ulang |

Extension tidak kompatibel **tetap terlihat** di manager beserta
alasan (`incompatibilityReason`) dan tombol bind nonaktif
(`SecondaryExtensionCompatibilityTile`). Yang disembunyikan hanya
paket tidak terpercaya (signature tidak dikenal).

## Cek ulang sebelum bind

Discovery bukan bukti akhir: extension bisa diperbarui ke API lain
sesudah discovery. Karena itu versi dinilai ulang dari metadata
paket terpasang **sebelum bind baru dan sebelum memakai ulang
binding lama** (`SecondaryExtensionClient.checkCompatibility`,
dipanggil bridge; channel IPC discovery segar + membuang client
cache bila paket berubah; `HutatsuExtensionIpcClient` gerbang
terakhir). Penolakan mengembalikan error
`incompatible_api_version` / `INCOMPATIBLE_API_VERSION` dengan
`compatibilityStatus` dan `apiVersion`.

## Metadata repo `apiVersion` (opsional, backward compatible)

Entri index repo boleh menyatakan `apiVersion` (bilangan).
`RepoSource.apiVersion` opsional: index lama tanpa field ini tetap
terbaca dan dinilai kompatibel (legacy); bila dinyatakan, statusnya
`RepoSource.apiCompatibility` dengan alasan
`apiIncompatibilityReason`. Nilai rusak menjadi status `invalid`,
bukan diam-diam kompatibel. Metadata APK terpasang tetap dinilai
ulang native sebelum bind — metadata repo tidak menggantikannya.

## Capabilities AIDL tanpa memecah API 1

`IHutatsuExtensionService` hanya ditambah di akhir interface:
`getCapabilities(requestId, callback)` sesudah `cancelRequest`,
sehingga transaction code metode API 1 tidak berubah. Extension
API 1 lama tetap bekerja; host yang memanggil `getCapabilities`
ke extension lama menerima error remote dan memperlakukannya
sebagai "capabilities tidak diketahui", bukan kegagalan extension.
Respons JSON: `{"apiVersion":1,"capabilities":["search",...]}`.

Menaikkan `MAX_SUPPORTED_API_VERSION` hanya boleh setelah kontrak
versi baru terbukti backward-compatible dengan cara yang sama
(tambah di akhir, metode lama tidak berubah) dan matriks test
diperbarui.

## Test matriks

- Kotlin: `HutatsuExtensionApiTest` — rentang, status
  0/1/2/negatif/null, `canBind`, nama wire.
- Dart: `secondary_extension_api_version_test.dart` — matriks
  model + tile manager (alasan tampil, bind nonaktif);
  `repo_source_api_version_test.dart` — metadata repo opsional.
