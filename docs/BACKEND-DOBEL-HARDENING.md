# Backend dobel + hardening

Keputusan dan bukti untuk permukaan backend yang tampak ganda atau
ber-CORS wildcard. Gate: `test/core/quality/backend_dobel_gate_test.dart`.

## Pair-TV: satu jalur resmi

- **Resmi: Edge Function Supabase `pair-tv`**
  (`supabase/functions/pair-tv/index.ts`). Aplikasi memanggilnya langsung
  (`lib/features/auth/tv_pairing_service.dart`, `functions.invoke('pair-tv')`)
  untuk `info`/`approve`/`poll`; halaman web tracker-login memakai
  `drop`/`exchange` di fungsi yang sama. `approve` memverifikasi JWT user
  di dalam fungsi, `poll` menuntut `tv_secret`, `drop` hanya menyimpan
  ciphertext yang digerbangi nonce TV.
- **`vercel/pair-tv/` bukan implementasi kedua.** Ia front-end web yang
  belum terintegrasi ke `site/` (situs belum menyajikan `/pair`) dan belum
  deploy. Server route-nya (`api/pair/_lib.js`) hanya memvalidasi user
  lalu meneruskan `{action, code}` ke `/functions/v1/pair-tv`; ia tidak
  membaca/menulis tabel `tv_pairings` dan tidak memegang secret pairing.
  Karena itu paket ini **tidak dihapus** (ia satu-satunya jalur pairing
  dari browser yang direncanakan) dan **tidak ditandai deprecated** —
  status jujurnya: belum terintegrasi, bukan jalur resmi kedua. Logika
  pairing baru wajib masuk Edge Function, bukan paket Vercel.

## BetaSeries OAuth: state, tanpa PKCE, verifikasi pemanggil

- Klien kini mengikat callback ke connect yang ia mulai: nonce `state`
  acak (`Random.secure`, 32 karakter) disimpan per akun+profil (atau
  session-only saat incognito), dikirim di URL authorize, dan callback
  yang state-nya hilang/tidak cocok ditolak fail-closed sambil tetap
  mengonsumsi marker one-shot (`lib/core/tracker/betaseries_service.dart`).
- **Tanpa PKCE, disengaja:** pertukaran code adalah confidential-client —
  secret hanya hidup di env Edge Function `betaseries-oauth`, tidak pernah
  di klien. Code curian tidak berguna tanpa secret itu.
- **Verifikasi pemanggil:** fungsi tidak menuntut JWT user Hutatsu karena
  connect tracker juga bekerja signed-out/guest; menuntut JWT akan
  mematahkan alur itu. Code otorisasi itu sendiri kredensialnya:
  sekali-pakai, berumur pendek, dan `decide.ts` memin redirect URI persis
  `hutatsu://auth/betaseries` sebelum secret dipakai, jadi fungsi ini
  bukan oracle pertukaran terbuka untuk callback lain. Env kredensial
  hilang = 503 fail-closed.

## CORS wildcard: dibuktikan aman tertulis

Empat titik wildcard, semuanya tanpa `Allow-Credentials` dan tanpa
cookie; gate melarang wildcard baru di luar daftar ini dan melarang
`allow-credentials` di seluruh permukaan backend:

| Titik | Kenapa wildcard aman |
| --- | --- |
| `supabase/functions/pair-tv/index.ts` | Halaman browser butuh CORS; `approve` tetap menuntut JWT user terverifikasi, `poll` menuntut `tv_secret`, `drop` hanya ciphertext. |
| `supabase/functions/betaseries-oauth/index.ts` | App native tidak butuh CORS; pemanggil browser tetap butuh code sekali-pakai asli. |
| `cloudflare/r2-assets/src/index.js` | Aset publik GET/HEAD saja, allowlist prefix, rate limit per IP, tidak ada data user. Wildcard adalah tujuan pintu aset publik. |
| `cloudflare/log-intake/src/index.js` | `/v1/logs` drop diagnostik tanpa auth by design (respons hanya kode referensi, cap 1 MB); `/v1/avatar-slot` tetap menuntut JWT user terverifikasi di header Authorization. |

Mempersempit origin tidak menambah perlindungan di keempatnya (pemanggil
non-browser mengabaikan CORS) dan akan mematahkan pemanggil browser/web
yang sah. Risiko sisa yang jujur: spam `/v1/logs` dari non-browser —
itu urusan rate-limit/WAF di depan Worker, bukan CORS.

Tidak ada migrasi ter-deploy atau secret yang disentuh di ronde ini.
