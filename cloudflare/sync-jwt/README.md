# Hutatsu sync door — Cloudflare C2 + C3 + C5 client

Thin authenticated doorway in front of the Supabase sync RPCs. It verifies
the caller's Supabase access token locally against the project JWKS,
validates the shape/size of a small sync batch, then forwards the caller's
**own JWT** to the PostgREST RPC so Postgres RLS / `auth.uid()` stays the
authority. There is **no service-role or secret key** in this Worker — only
the publishable key the app already ships. A leaked Worker config opens no
user data.

## Status (honest)

The C3 merge RPCs are live in the owner's Supabase project
(migration `20261218020000_sync_merge.sql`) and wired here:
`SYNC_RPC_PUSH = "sync_push"`, `SYNC_RPC_PULL = "sync_pull"`, so
`GET /health` reports `rpc_configured: true, sync_available: true`.
The C5 app client now calls them: all 8 sync remotes enqueue
persistent local mutations, push in chunks of 1–50 with
backoff+jitter, pull by `server_seq` cursor with tombstones, and
surface `base_version` mismatches as explicit persisted conflicts
(per-collection merge rules are still an owner decision, so the
client never auto-resolves). Exclusive mutations (viewer-profile
writes, backup upload) push only while holding the C4 profile
lease; the fencing token is not yet asserted inside the
`sync_push` transaction. Nothing is accepted, queued, stored, or
merged in the Worker itself — Postgres decides. No fake acks,
ever. Two-device verification with a real account token is still
outstanding.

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

## C3 RPC contract (live in Postgres)

Authenticated-only RPCs (revoke `public`/`anon`, grant `authenticated`):

```sql
sync_push(p_batch jsonb) returns jsonb
  -- p_batch = { "mutations": [ { client_mutation_id, collection,
  --   item_id, base_version?, payload, deleted? }, ... ] }
  -- -> { ok, results: [ { client_mutation_id, status:
  --      applied|conflict, version?, server_seq?, replayed?,
  --      error?, server_version?, server_payload? } ],
  --      latest_seq }
sync_pull(p_since_seq bigint, p_limit int, p_collection text)
  returns jsonb
  -- -> { ok, items: [ { collection, item_id, payload, version,
  --      server_seq, deleted, deleted_at, updated_at } ],
  --      next_cursor, has_more }
```

The Worker returns that RPC object **flat** as the HTTP 200 body
(`{ok, results|items, ...}`, refusal `{ok:false, error}`) — no
`{ok:true, data}` envelope (AY1: the envelope made every client
200 an `invalid_response` and the mutation queue never acked).
An RPC body outside the contract is a retryable
`502 upstream_error`. Clients also unwrap the legacy envelope
during the transition, so deploy order does not matter.

Identity inside the RPC is `auth.uid()` from the forwarded JWT; no
user id inside `p_batch` is trusted. Collections are allowlisted to
the 8 sync remotes (9 names: `mylist`, `history`, `reading_history`,
`viewer_profiles`, `categories`, `series_groups`, `subscriptions`,
`notifications`, `backups`); anything else is `invalid_request`.

Merge is conservative and fail-closed: per-collection semantics
(progress=max, history=union, settings=LWW) are an owner decision
not yet made, so every collection uses optimistic `base_version`
(absent/0 = must not exist). A mismatch is an explicit per-item
`conflict` with the server truth — never a silent overwrite.
`client_mutation_id` is idempotent: an identical replay returns the
stored result flagged `replayed` (retry must resend the mutation
unchanged, including `base_version` presence); reusing the id with
different content conflicts as `mutation_id_reused`. Deletes are
tombstones (`deleted_at`, payload cleared) pulled like any change,
with no purge — retention is the safe default (grace at least
90 days before any future reviewed compaction). `server_seq` is a
per-user monotonic counter allocated inside the push transaction;
pull cursors never depend on client clocks. The 32 KB mutation cap
also binds `backups`: oversized backup payloads are rejected
explicitly, never truncated (the C5 client rejects oversized backups explicitly; chunked backup transport is a separate owner decision).

## Run / test / deploy

```sh
node --test sync.test.mjs   # 17 tests, generated ES256 keypair, no network
wrangler deploy             # from this directory
curl https://hutatsu-sync.njirlah.workers.dev/health
curl -i -X POST https://hutatsu-sync.njirlah.workers.dev/sync/pull \
  -H 'content-type: application/json' -d '{"since_seq":0}'   # expect 401
```
