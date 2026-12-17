# Hutatsu Supabase keep-alive (Cloudflare C1)

Cron-only Cloudflare Worker that calls the `keepalive_ping` RPC on the
owner's Supabase project four times a day (`17 */6 * * *`, UTC), so the
free-tier project sees real database activity even in a quiet week.

**Honest limit:** this reduces the chance of the free-tier inactivity
pause; it is not a guarantee. Only a paid Supabase plan guarantees the
project never pauses.

## Pieces

- `src/index.js` — `scheduled` handler pings the RPC and throws on any
  failure (missing bindings, non-2xx, or a result that does not prove a
  fresh ping was recorded), so a broken ping shows up as a failed cron
  invocation instead of silently doing nothing. `GET`/`HEAD /health` only
  reports whether the bindings exist — 503 when they do not, so an uptime
  monitor goes red on a broken Worker. It never pings, and there is no
  HTTP trigger. Note `/health` proves the Worker is up and configured; it
  does not prove the last cron run succeeded — that is in the Worker's
  cron-event logs (observability is enabled).
- `keepalive.test.mjs` — `node --test keepalive.test.mjs` (Node 22).
- `../../supabase/migrations/20261218000000_keepalive_ping.sql` — single-row
  state table (RLS on, no policies, no direct grants) plus a
  `security definer` RPC that requires a secret token (only its SHA-256
  hash is stored, in the private state row), writes at most once an hour,
  and returns only the last-ping timestamp. The publishable key is public
  by design, so the token is what stops strangers recording pings or
  writing through the RPC; the hourly guard additionally bounds writes.
  Honest residue: anyone can still call the RPC with a wrong token and
  cost one primary-key lookup plus a hash per call — only platform rate
  limits bound that volume.

## Deploy

1. Apply the migration to the Supabase project, generate a long random
   token, store its SHA-256 hash in `keepalive_state.token_hash` (SQL in
   the migration footer), and keep the token itself out of git.
2. `wrangler deploy` from this directory (or upload via the Cloudflare API
   with the same bindings + cron trigger), then
   `wrangler secret put KEEPALIVE_TOKEN`.
3. Check `GET /health` on the workers.dev URL, point an uptime monitor at
   it, and watch the first cron invocation in the Cloudflare dashboard
   (Workers → hutatsu-keepalive → Logs / Cron Events).

Rotating the publishable key means updating both `wrangler.toml` here and
`lib/core/environment.dart` in the app. Rotating the keep-alive token
means updating the hash in Supabase and the Worker secret together.
