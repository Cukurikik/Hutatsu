# Hutatsu sync door — Cloudflare C2

Thin authenticated doorway in front of the Supabase sync RPCs. It verifies
the caller's Supabase access token locally against the project JWKS,
validates the shape/size of a small sync batch, then forwards the caller's
**own JWT** to the PostgREST RPC so Postgres RLS / `auth.uid()` stays the
authority. There is **no service-role or secret key** in this Worker — only
the publishable key the app already ships. A leaked Worker config opens no
user data.

## Status (honest)

The C3 merge RPCs do not exist yet. `SYNC_RPC_PUSH` / `SYNC_RPC_PULL` are
empty, so:

- `GET /health` → `configured: true, rpc_configured: false,
  sync_available: false`
- Authenticated `POST /sync/push|pull` → structured
  `503 { error: "sync_unavailable", reason: "rpc_not_configured" }`

Nothing is accepted, queued, stored, or merged here. The client must keep
its local queue and retry later. No fake acks, ever.

## Auth (fail-closed, generic 401)

- `Authorization: Bearer <JWT>` only; token ≤ 8 KB; never logged.
- `alg` allowlist **ES256 / RS256** (asymmetric). HS256 legacy
  shared-secret tokens and `none` are rejected — no shared secret is
  spread to Cloudflare. Verified live 2026-12-18: the owner project's
  JWKS publishes one EC ES256 signing key.
- `kid` required, must exist in
  `<SUPABASE_URL>/auth/v1/.well-known/jwks.json`. JWKS is cached in the
  isolate for 10 min; an unknown kid triggers at most one refresh per
  60 s (rotation pickup without a fetch-amplification hole), then 401.
  JWKS unreachable → honest `503 jwks_unavailable`, not a fake 401.
- Claims: `iss` exactly `<SUPABASE_URL>/auth/v1`, `aud` includes
  `authenticated`, `role` = `authenticated`, `exp`/`iat`/`nbf` with 60 s
  leeway, `sub` must be a UUID and is the only identity source — a
  `user_id` in the body that differs from `sub` is rejected (403).
- Signature verified with WebCrypto against the JWK for that `kid`.

## Batch limits (Workers Free CPU = 10 ms/invocation)

- Body ≤ 256 KB (stream-capped, never fully buffered past the cap),
  `application/json` only.
- Push: 1–50 mutations per chunk (`413` + `max_mutations` beyond that —
  the client chunks its backlog), each mutation ≤ 32 KB serialized,
  unique `client_mutation_id` (1–128 chars), `collection`
  `^[a-z][a-z0-9_]{0,63}$`, `item_id` 1–256 chars, optional
  `base_version` ≥ 0, `payload` required unless `deleted: true`.
- Pull: `since_seq` ≥ 0 (server sequence cursor, never client clock),
  `limit` 1–100 (default 50), optional `collection` as above.
- Upstream response capped at 1 MB; upstream error bodies are never
  echoed or logged — only mapped structured errors reach the client
  (RPC missing/not granted → `503 rpc_not_ready`, upstream 401/403 →
  401, anything else → 502).
- No CORS: the client is the native app, not a browser. No per-IP rate
  limit binding yet — platform limits apply; revisit before C5 rollout
  if abuse shows up. If measured CPU proves >10 ms consistently, the
  honest exits are Workers Paid ($5) or a Supabase Edge Function —
  an owner decision, not a silent limit raise.

## C3 RPC contract (to implement in Postgres)

Authenticated-only RPCs (revoke `public`/`anon`, grant `authenticated`),
merge/idempotency/tombstone rules decided per collection in C3 — not
invented here:

```sql
<SYNC_RPC_PUSH>(p_batch jsonb) returns jsonb
  -- p_batch = { "mutations": [ { client_mutation_id, collection,
  --   item_id, base_version?, payload, deleted? }, ... ] }
<SYNC_RPC_PULL>(p_since_seq bigint, p_limit int, p_collection text)
  returns jsonb
```

Identity inside the RPC is `auth.uid()` from the forwarded JWT; the RPC
must not trust any user id inside `p_batch`.

## Run / test / deploy

```sh
node --test sync.test.mjs   # 17 tests, generated ES256 keypair, no network
wrangler deploy             # from this directory
curl https://hutatsu-sync.njirlah.workers.dev/health
curl -i -X POST https://hutatsu-sync.njirlah.workers.dev/sync/pull \
  -H 'content-type: application/json' -d '{"since_seq":0}'   # expect 401
```
