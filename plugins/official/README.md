# Repo Resmi Plugin Hutatsu

Sumber repo resmi plugin Hutatsu. Index publik yang
dibaca aplikasi diterbitkan dari folder ini; aplikasi
mengenalnya lewat konstanta bawaan
`hutatsuPluginOfficialIndexUrl`
(`https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins/index.json`),
dan hanya URL index bawaan itulah yang memberi
provenance **official**. Index URL yang dimasukkan
pengguna selalu **community**, dan klaim official pada
record tersimpan dari index non-bawaan dibuang saat
dimuat.

## Struktur

```
plugins/official/
  registry.json                  sumber kebenaran daftar plugin resmi
  index.json                     hasil generator (ter-commit, diterbitkan)
  metadata-basic/1.0.0/
    artifact.json                paket deklaratif (di-hash sha256)
    entry.json                   entry deklaratif (di-pin hash saat pasang)
```

- `registry.json`: `{schemaVersion, baseUrl, plugins}`.
  Tiap plugin menyatakan id, nama, versi, kind,
  capabilities, nsfw, minAppVersion, author, homepage,
  `artifactPath`, dan `entryPath` (relatif terhadap
  folder ini). Registry **tidak** menyimpan sha256 —
  hash dihitung generator dari byte artefak persis,
  supaya hash tidak bisa basi diam-diam.
- `index.json`: hasil `tool/generate_official_plugin_index.dart`,
  berisi manifest utuh per plugin (entry/artifact URL =
  `baseUrl` + path, sha256 artefak) dan `generatedAt`
  UTC format ketat berzona. Jangan edit manual.

Id plugin resmi tetap tunduk parser anti-impersonasi
yang sama dengan plugin pihak ketiga: namespace
`hutatsu.*`, segmen `official`, dan klaim teks
"Hutatsu Official" terlarang di manifest mana pun.
Provenance official datang dari URL index bawaan
aplikasi, bukan dari id/nama/author. Seed pertama
karena itu memakai id `app.hutatsu.metadata.basic`
dan author `Hutatsu`.

## Menambah / memperbarui plugin resmi

1. Buat folder `<slug>/<versi>/` berisi `artifact.json`
   dan `entry.json` deklaratif:
   - artefak: `{schemaVersion: 1, id, kind, version,
     capabilities, runtime: "declarative", provides}`
     — identitas wajib cocok registry, tanpa field
     kredensial/network apa pun;
   - entry: `{schemaVersion: 1, id,
     entrypoint: "declarative", hooks}` — hooks wajib
     subset capabilities registry.
2. Tambah entri di `registry.json` (field di luar
   daftar tertutup ditolak generator; path wajib
   relatif bersih tanpa traversal/absolut; id dan path
   tidak boleh duplikat).
3. Generate + verifikasi:

   ```
   dart run tool/generate_official_plugin_index.dart
   dart run tool/generate_official_plugin_index.dart --check
   ```

   Generator memvalidasi tiap manifest dan index utuh
   dengan parser plugin aplikasi yang sama
   (fail-closed, exit nonzero bila ada yang tidak
   cocok). `--check` membuktikan `index.json`
   ter-commit cocok registry + hash artefak tanpa
   menulis (generatedAt diabaikan selain formatnya).
4. Commit registry + artefak/entry + `index.json`
   hasil generate bersama-sama.
5. Publish (di bawah), lalu verifikasi URL publik
   mengembalikan byte yang sama dengan `index.json`
   ter-commit.

Naik versi plugin = folder versi baru + entri registry
diperbarui + generate ulang. Byte artefak versi lama
jangan diubah: hash-nya ter-pin di index/record
pengguna, perubahan byte membuat install/update
menolak karena hash tidak cocok.

## Publish ke R2

Tujuan: bucket R2 di belakang
`hutatsu-assets.njirlah.workers.dev`, prefix
`ext-index/plugins/`. Unggah persis struktur folder
ini (tanpa `registry.json` dan README):

```
ext-index/plugins/index.json
ext-index/plugins/metadata-basic/1.0.0/artifact.json
ext-index/plugins/metadata-basic/1.0.0/entry.json
```

Urutan aman: unggah artefak + entry dulu, `index.json`
terakhir, supaya index publik tidak pernah menunjuk
byte yang belum ada. Content-Type `application/json`.
Sesudah unggah, ambil ulang ketiga URL publik dan
cocokkan byte/hash-nya dengan repo sebelum menyatakan
live.

**Wajib republish sebelum 30 hari.** Gate aplikasi
menolak index dengan `generatedAt` lebih tua dari
30 hari (`generatedAtStale`) dan yang lebih dari
24 jam di masa depan. Republish = jalankan generator
(generatedAt segar; isi lain sama bila registry tidak
berubah), commit `index.json`, unggah ulang. Jadwalkan
jauh sebelum batasnya, bukan di hari ke-30.

## Gate, hash, provenance di aplikasi

- Tile "Repo resmi Hutatsu" di Settings → Plugin
  membuka preview index resmi satu ketuk lewat jalur
  yang sama dengan index community: gate Kids /
  incognito / identitas belum termuat memblokir
  sebelum fetch, plugin NSFW tersembunyi selama
  toggle 18+ mati, consent per kemampuan (sensitif
  wajib centang satu-satu) menampilkan author,
  provenance, URL index, dan host+path artefak/entry.
- Install memverifikasi sha256 byte artefak terhadap
  manifest sebelum tercatat, mem-pin hash entry, dan
  plugin terpasang **nonaktif** di semua profil sampai
  diaktifkan per profil melewati gate lagi.
- Update yang mengubah ikatan persetujuan (versi,
  kemampuan, hash, URL, nama, author, minAppVersion,
  NSFW, homepage) atau provenance wajib consent
  eksplisit baru.

## Caveat jujur

- **Eksekusi plugin belum ada.** Plugin resmi seed ini
  deklaratif: artefak/entry menyatakan kemampuan dan
  hook metadata (poster, rating, lirik, rekomendasi),
  tetapi aplikasi belum menjalankan kode plugin apa
  pun — install hanya mencatat + memverifikasi, dan
  banner Settings menyatakan itu apa adanya. Seam
  eksekusi nanti wajib fetch ulang, cocokkan pin hash
  artefak+entry, gate penuh, dan isolasi sebelum
  menjalankan apa pun; format runtime non-deklaratif
  ditolak generator sampai seam itu ada.
- Index publik yang belum diterbitkan / sudah basi
  membuat tile resmi gagal jujur dengan pesan gate
  index (fetch gagal / index basi), bukan diam-diam
  beralih ke sumber lain.
- Server-green bukan device-green: alur tile resmi
  tetap butuh uji perangkat/TV fisik.
