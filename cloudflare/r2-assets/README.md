# Hutatsu public assets — Cloudflare C6 (R2 + Images)

Worker door over the private R2 bucket `hutatsu-public-assets`, for **Hutatsu's own
public assets only**:

| Prefix | Contents |
|---|---|
| `og/` | Landing / Open-Graph images |
| `icons/` | Extension icons |
| `ext-index/` | Extension index JSON (versioned, hash-pinned) |
| `release/` | `release.json` mirror |
| `placeholder/` | Placeholder covers |

Hard boundaries (from `RENCANA-CLOUDFLARE-MAKSIMAL.md` C6 and
`CLOUDFLARE-CHECK-STORAGE-SEC.md` §1):

- **Avatars and user data stay in Supabase** (RLS-bound, delete-account
  cleans up). Nothing user-bound is ever uploaded here.
- **External covers are not mass-mirrored** — copyright, staleness, and
  the 10 GB free tier. Placeholder + app-side metadata cache instead.
- **Images transforms: max 2 fixed variants** (`?v=w320`, `?v=w640`),
  own raster assets only, via the Images binding (the account has
  0 zones, so no `/cdn-cgi/image/` and no R2 custom domain; output
  format is negotiated from `Accept`: avif > webp > jpeg). Free tier
  is 5,000 unique transforms/month, no Images storage on Free;
  transforming every external cover would exhaust it mid-month
  (error 9422), at which point the Worker serves original bytes.
- **R2 bills past its free tier** (10 GB, 1M Class A, 10M Class B,
  egress free) instead of pausing. A billing alert is mandatory before
  the bucket opens — the Worker enforces this (below).

## Current state

Billing alert verified live 2026-12-18: policy "Default budget alert
(auto-created)", type `billing_budget_alert`, $10 threshold, email
mechanism, **enabled** — so `BILLING_ALERT_CONFIRMED = "true"` in
`wrangler.toml`. Bucket `hutatsu-public-assets` (private, public-assets
only; the 5 pre-existing buckets of other projects are untouched) and
Worker `hutatsu-assets` on workers.dev are the live door; see the
deploy record in the round report. If the alert is ever disabled, flip
the var to `"false"` and redeploy — the Worker then answers
`503 {"configured": false}` instead of serving from an unwatched
billable bucket.

## Worker behaviour

- `GET`/`HEAD` only (405 otherwise). No listing, no writes.
- Allowlist prefixes + extensions (images, plus JSON under
  `ext-index/`/`release/` only). Content-Type is derived from the key
  and cross-checked against stored metadata; a mislabelled upload is
  refused (502), SVG gets a `sandbox` CSP, everything `nosniff`.
- Path traversal, backslash, any %-encoding, `//`, dot segments are
  refused (404). Only query allowed: `?v=w320|w640`.
- Cache: versioned names (`-v2`, `/v7/`, `-<hash>`, `-1.2.3`) are
  `immutable` for a year; JSON revalidates after 300 s, other images
  after 1 h. ETag/`If-None-Match` honoured.
- `?v=` transforms through the Images binding at the fixed width,
  format negotiated from `Accept` (an explicit `q=0` refusal is
  honoured). Any transform failure (quota 9422, bad input) or a
  missing binding serves the original bytes with
  `X-Hutatsu-Transform: fallback-original`. That fallback is its
  own representation: original Content-Type, a `-fallback` ETag
  (never the variant ETag), and a short `max-age=60,
  must-revalidate` cache (never `immutable`), so a transient
  transform outage cannot poison caches with untransformed bytes.
  HEAD never burns a transform and reports the representation a
  GET would produce — without the Images binding that is the
  fallback, not the variant. A `304` likewise carries the
  Content-Type/transform/cache of the representation its ETag
  names (original, variant, or fallback).
- `/health` reports `configured`, bucket bound/unbound, billing-alert
  flag, `images: binding | fallback-original`, and
  `rateLimit: binding | unbound`.
- Anti-abuse budget (B14): every request — asset, index JSON,
  health, wrong method, off-allowlist scan — is counted against a
  per-client-IP budget (Workers Rate Limiting binding, 600
  weighted units/60 s per Cloudflare location) BEFORE any
  R2/Images work. Weights: plain asset 1, transform variant 5,
  `ext-index/`+`release/` JSON 20, health 60, invalid 20. Over
  budget: `429 {error: rate_limited}` + `Retry-After: 60` (the app
  already honours 429: index fetch stops incl. mirrors, retry
  cooldown persists). Identity is `CF-Connecting-IP` only;
  `X-Forwarded-For` is never trusted and there is no client
  secret — the door is public, the budget is the protection.
  Fail-closed like the billing gate: no `RATE_LIMITER` binding or
  a limiter error means `503`, never silently serving an
  unprotected billable bucket. The binding is approximate and
  per-location by design (flood cap, not exact accounting), and
  IPs are shared (NAT), which is why weights stay modest.
  `GET`/`HEAD` with a body is refused (`400 bad_body`).

Tests (pure node, fake bucket, no network):

```
node --test cloudflare/r2-assets/assets.test.mjs
```

## Runbook — owner gates

1. **Billing alert (done, verified 2026-12-18).** Default budget
   alert, $10, email, enabled. Do not create/change alerts without
   the owner. If it is disabled, set `BILLING_ALERT_CONFIRMED =
   "false"` and redeploy before anything else.
2. **Bucket.** `hutatsu-public-assets`, Standard storage class
   (Infrequent Access has no free tier), private — the Worker is the
   only door. Never enable the `r2.dev` public URL (rate-limited,
   not for production) and never put user data/avatar/mirrored
   external covers in it. S3 tokens, if used for uploads, are
   least-privilege per bucket.
3. **Deploy.** `wrangler deploy` from this directory (wrangler
   >= 4.36 for the `[[ratelimits]]` binding; code + `wrangler.toml`
   together — deploying the code without the binding fail-closes
   the door to 503). Before deploying, confirm `namespace_id`
   14019 is unused by any other rate-limit binding in the account
   (a shared id shares counters). Verify `/health` is 200
   `configured:true` with `rateLimit:"binding"`, upload one test
   asset under an allowlisted prefix, fetch original + `?v=w320` +
   `?v=w640`, confirm a traversal/off-allowlist path 404s, and
   confirm a burst past the budget answers 429 + `Retry-After`.
4. **Custom domain (owner gate — domain, later).** `skom.id` lives in
   another Cloudflare account and this account has 0 zones, so
   `cdn.<domain>` waits for the domain decision. When a zone exists,
   attach it to this Worker; the Images-binding path keeps working
   unchanged. Until then workers.dev is the door.
5. **Uploads.** Publish versioned file names (`og/landing-v2.png`,
   `ext-index/index-v7.json`) so immutable caching is safe; never
   overwrite a versioned object. Audit bucket contents before opening
   a new prefix: public assets only.
6. **App side.** `lib/core/public_assets/public_asset_resolver.dart`
   builds asset + variant URLs and the original-URL fallback chain;
   its base URL defaults to the live Worker and can be overridden
   with `--dart-define=PUBLIC_ASSETS_BASE_URL=...`.

## Observability (BE9)

Every kept request emits one structured event (route class
health/index/release/asset/invalid, status, transform, country/
colo/ASN, optional salted `ipHash`; never raw IP, headers, query
string, or unvalidated paths) to Workers Logs, and to Axiom when
`AXIOM_DATASET` + the `AXIOM_TOKEN` secret are set. Unset =
console-only, serving unchanged; `/health` reports
`logs: "axiom" | "console-only"`. Schema, sampling, dashboard
queries/monitors and the activation runbook:
`cloudflare/observability/README.md`.
