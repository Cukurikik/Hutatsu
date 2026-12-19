# Monitoring Hutatsu (Better Stack)

Status page publik: subdomain `hutatsu` (Better Stack Uptime).
Semua monitor di bawah terpasang sebagai resource status page tersebut.
Alert bawaan akun Better Stack (email pemilik akun); kanal WhatsApp
tidak tersedia lewat jalur resmi tanpa kredensial/integrasi baru.

| Monitor | Target | Interval | Status awal |
|---|---|---|---|
| Hutatsu Supabase Auth | Supabase Auth `/auth/v1/health` | 180 dtk | up |
| Hutatsu GitHub Repo | github.com/Cukurikik/Hutatsu | 300 dtk | up |
| Hutatsu Keep-Alive | hutatsu-keepalive Worker `/health` | 300 dtk | up |
| Hutatsu Sync Worker | hutatsu-sync Worker `/health` | 180 dtk | up |
| Hutatsu Extension Index R2 | hutatsu-assets Worker `/ext-index/plugins/index.json` (membuktikan Worker + R2 index ekstensi) | 180 dtk | up |
| Hutatsu Web | hutatsu.vercel.app | 300 dtk | up |
| Hutatsu Landing | hutatsu-landing.pages.dev | 180 dtk | up |

Catatan: root hutatsu-assets menjawab 404 by design, jadi yang
dimonitor adalah index JSON-nya, bukan root. Monitor `google.com`
bawaan akun bukan milik Hutatsu dan tidak dipasang ke status page.
