# Kontrak backend Hutatsu — inventaris 5 permukaan

Sumber kebenaran status permukaan backend. Gate drift:
`test/core/backend/backend_contract_gate_test.dart` — permukaan baru
yang tidak terdaftar di sini, atau kontrak client yang tidak ada
lawanannya di server, menggagalkan test. Tanpa secret di dokumen ini:
nama env boleh, nilai tidak pernah.

Status: **client** = dipanggil aplikasi; **server-only** = dipanggil
mesin/operator, bukan aplikasi; **belum-terintegrasi** = kode ada,
belum tersambung ke permukaan live; **deprecated** = jangan dipakai
baru, menunggu penghapusan/gerbang owner; **gerbang-owner** =
keputusan/deploy di tangan owner, kode tidak boleh mengklaim live.

## 1. Supabase (`supabase/`)

Client: `Environment.supabaseUrl` (override `--dart-define` berpasangan
dengan anon key), Auth `/auth/v1/health` + `/auth/v1/settings`,
PostgREST `/rest/v1` (lease), tabel `profiles` + `tv_pairings`,
bucket storage `avatars` (migrasi `0003_storage.sql`).

Edge Functions (`supabase/functions/<nama>/index.ts`):

| Fungsi | Pemanggil | Status |
| --- | --- | --- |
| `betaseries-oauth` | client `functions.invoke` (tukar code OAuth) | client |
| `delete-account` | client `functions.invoke` (hapus akun) | client |
| `pair-tv` | client `functions.invoke` + web pair (lihat §3) | client |
| `migrate-account` | tidak ada pemanggil client (verifikasi backend lama Appwrite; akun lama tidak dimigrasi, daftar ulang) | deprecated |

RPC client (`.rpc(...)`, wrapper `_rpc(...)`, konstanta `rpcName`)
wajib ada definisinya di `supabase/migrations/*.sql`:
`delete_my_account`, `join_watch_room`, `leave_watch_room`,
`profile_lease_acquire`, `profile_lease_heartbeat`,
`profile_lease_release`, `profile_lease_assert`, `search_catalog`.
Satu pengecualian terdaftar: `profile_lock` hidup di permukaan
server/sync (§4), bukan migrasi Supabase — client hanya memanggilnya
bila `VPS_SYNC_URL` dikonfigurasi eksplisit, selain itu jujur
`sync_unavailable`.

RPC server-only dari migrasi: `sync_push`/`sync_pull` (lewat Worker
sync-jwt §2), `keepalive_ping` (lewat Worker keepalive §2), sisanya
trigger/job internal (`hutatsu_job_*`, `hutatsu_db_cleanup`,
`enforce_*`, `record_mylist_sync_delete`, dan sejenisnya) — bukan
kontrak client, jangan dipanggil aplikasi.

Migrasi ter-deploy adalah gerbang owner: ronde kontrak tidak
mengubah/menghapus migrasi yang sudah ter-deploy. `supabase/vps/`
adalah varian VPS (schema `sync_api`) dari migrasi bernama sama —
deprecated mengikuti permukaan §4, bukan sumber kebenaran hosted.

Catatan duplikat jujur: hapus akun punya dua jalur server
(`delete-account` Edge Function dan RPC `delete_my_account`);
keduanya dipakai client untuk tahap berbeda (preflight/final RPC,
permintaan server Edge Function). Penyatuan jalur adalah keputusan
terpisah, bukan diam-diam di ronde ini.

## 2. Cloudflare (`cloudflare/`, 7 Worker + 1 pustaka)

| Direktori | Worker (`wrangler.toml` name) | Kontrak | Status |
| --- | --- | --- | --- |
| `sync-jwt/` | `hutatsu-sync` | `POST /sync/push`, `POST /sync/pull`, `GET /health` → RPC `sync_push`/`sync_pull` | client (`Environment.syncWorkerUrl`) |
| `r2-assets/` | `hutatsu-assets` | prefix `ext-index/`, `release/`, aset publik, `GET /health` | client (`Environment.publicAssetsBaseUrl`) |
| `log-intake/` | `hutatsu-logs` | `POST /v1/logs`, `POST`/`DELETE /v1/avatar-slot`, `GET /health` | client (`kLogIntakeUrl`) |
| `ext-packages/` | `hutatsu-ext-packages` | `GET /ext-index/{official,community}/index.json`, `GET /ext-packages/.../*.apk`, `GET /health` | belum-terintegrasi ke client (index client hari ini lewat `hutatsu-assets` prefix `ext-index/`; pipeline publish server/CI) |
| `keepalive-supabase/` | `hutatsu-keepalive` | cron → RPC `keepalive_ping`, `GET /health` | server-only |
| `vps-backup/` | `hutatsu-vps-backup` | `PUT`/`GET /v1/backup/<file>.dump` (token operator) | server-only, mengikuti §4 |
| `pages-landing/` | `hutatsu-landing` | cermin statis landing (Pages) | server-only; situs utama §5, cermin disengaja |
| `observability/` | — (pustaka `log.mjs`, tanpa wrangler) | event terstruktur Worker → Axiom/Grafana | pustaka bersama, bukan Worker kedelapan |

Angka "8 worker" di audit lama = 7 Worker ber-wrangler + pustaka
observability. Jangan mengklaim Worker kedelapan.

## 3. Vercel paket (`vercel/`, belum terintegrasi ke `site/`)

Situs `site/` sudah ada di branch utama; paket di bawah ini **belum
tersalin/terintegrasi** ke root situs (tidak ada rute `/pair`,
`/admin`, `/auth` di `site/`). Klaim lama "branch situs belum merge"
sudah tidak benar dan tidak boleh dipakai lagi.

| Paket | Rute API | Status |
| --- | --- | --- |
| `pair-tv/` | `api/pair/{login,logout,session,info,approve}` → meneruskan ke Edge Function `pair-tv` (§1) | belum-terintegrasi; bukan implementasi pairing kedua yang berdiri sendiri — keputusan resmi/deprecated pasangan ini milik ronde backend-dobel |
| `auth-email/` | `api/auth/{confirm,forgot,resend,update-password}` | belum-terintegrasi; `site/` masih placeholder `/reset-password/` + `/confirm-email/`, gerbang owner SMTP/domain |
| `admin/` | `api/admin/{login,logout,mfa,session,overview,users,pairings,audit}` | belum-terintegrasi, read-only, gerbang owner |
| `observability/` | `health.json` + `analytics-guard.js` (tanpa API) | belum-terintegrasi |
| `custom-domain/` | — (rencana + validator saja) | deprecated: owner memutuskan tetap workers.dev/pages.dev/vercel.app tanpa domain sendiri; jangan dihidupkan tanpa perintah baru |

## 4. Server sync lama (`server/sync/`)

Permukaan VPS lama: PostgREST + Caddy + bridge. Client hanya
menyentuhnya bila `VPS_SYNC_URL` dikonfigurasi eksplisit (default
`.invalid`, jujur tidak tersedia): RPC `profile_lock`
(`sql/013_profile_pin_locks.sql`), `/klipy/v1/*` (proxy GIF),
`/stremio/v1/{configuration,seal,open}`. Rute Caddy lain
(`/history`, `/mylist`, `/auth-routing/v1.json`, `/auth/v1/*`,
`/rest/v1/*`, `/storage/v1/*`, `/functions/v1/pair-tv`) adalah
kontrak server lama untuk klien lama/bridge, bukan kontrak client
baru. Status: **deprecated/gerbang-owner** — migrasi server
ter-deploy dan issuer lama tidak disentuh ronde kontrak; penghapusan
menunggu keputusan owner. Cloud sync client hari ini lewat §2
sync-jwt, bukan permukaan ini.

## 5. Situs (`site/`, Vercel)

Statis + API translator: `POST /api/v1/translate`,
`GET /api/v1/languages`, `GET /api/v1/health`
(`site/api/v1/*.js`, inti `site/api/_lib/core.cjs`). Client aplikasi
tidak memanggil API translator ini hari ini (kontrak web, fail-closed
tanpa env). Rute halaman: `/`, `/en/`, `/download/`, `/privacy/`,
`/open/` (deeplink `hutatsu://open`), placeholder
`/reset-password/` + `/confirm-email/` (alur nyata §3 auth-email).
`Environment.siteBaseUrl` menunjuk situs ini; `/pair/` dan
`/tv-connect/` belum disajikan situs (paket §3 belum terintegrasi)
sehingga tautan web pair belum bekerja — deeplink `hutatsu://pair`
yang bekerja. Jangan mengklaim sebaliknya.

## Aturan drift

1. Fungsi/RPC/tabel/bucket yang dipanggil client wajib ada lawanannya
   di permukaan yang terdaftar di sini.
2. Worker/paket/rute API baru wajib masuk inventaris ini pada commit
   yang sama.
3. Permukaan deprecated tidak boleh mendapat pemanggil client baru.
4. Status live hanya dari bukti deploy, bukan dari keberadaan kode.
