# Worker observability — Axiom/Grafana (BE9)

One structured event per kept Worker request (`log.mjs`), emitted
to Workers Logs always and to an Axiom dataset when configured.
First wired door: `hutatsu-assets` (`cloudflare/r2-assets/`), the
public extension-index/assets door — the abuse surface. Other
Workers adopt it by wrapping their fetch handler with `observe()`
and a route classifier; do that in their own rounds so each door's
privacy review stays separate.

## Event schema

`_time, event=worker_request, worker, build, routeClass`
(`health|index|release|asset|invalid`), `method, status,`
`sampleRate`, optional `key` (allowlist-validated public asset key
only), `transform`, `retryAfter`, `durationMs`, `country`, `colo`,
`asn`, optional `ipHash`.

Never logged: raw IP, headers, cookies, credentials, query string,
user agent, unvalidated paths. `ipHash` is an HMAC-SHA256
fingerprint that exists only when the `LOG_IP_SALT` secret is set —
without a secret salt an IPv4 hash is brute-forceable, so the field
is absent by default. Rotate the salt to reset offender history.

Sampling: errors + health/index/release/invalid always kept;
plain successful asset serves sampled at `LOG_SUCCESS_SAMPLE`
(default 0.1) with `sampleRate` recorded for extrapolation.

Failure posture: logging never blocks or breaks serving
(`ctx.waitUntil`, 2 s sink timeout, failures swallowed to one
`log_sink_failed` console marker). The Axiom token is only sent to
the two official Axiom edge hosts (allowlist in `log.mjs`), so a
tampered `AXIOM_EDGE` var cannot exfiltrate it.

## Configuration (all optional; unset = console-only)

| Binding | Kind | Meaning |
|---|---|---|
| `AXIOM_DATASET` | var | dataset name, e.g. `hutatsu-worker` |
| `AXIOM_EDGE` | var | Axiom edge base URL (allowlisted hosts only) |
| `LOG_SUCCESS_SAMPLE` | var | 0..1, default 0.1 |
| `LOG_MAX_PER_MIN` | var | per-isolate sink cap 60..6000, default 600 |
| `AXIOM_TOKEN` | **secret** | Axiom API token, ingest-only for the dataset |
| `LOG_IP_SALT` | **secret** | enables `ipHash` offender fingerprints |

`/health` on the assets door reports `logs: "axiom" | "console-only"`
so activation is verifiable without exposing any secret.

## Owner gates — activation (not done in BE9)

Verified 2026-12-19 via the existing connectors: Axiom account
reachable (HTTP 200) but holds only shared demo datasets — no
Hutatsu dataset yet; Grafana Cloud reachable (HTTP 200) with one
instance, currently **paused**, and its instance host is not
registered with the connector, so dashboards/datasources cannot be
created live through it yet. No new credential was created or
placed in code/chat in this round.

To activate, in order:

1. Create Axiom dataset `hutatsu-worker` (retention: owner choice,
   30 d is plenty for abuse triage) and an ingest-only API token
   scoped to it.
2. `wrangler secret put AXIOM_TOKEN` (+ `LOG_IP_SALT` with a fresh
   random value if offender fingerprints are wanted) in
   `cloudflare/r2-assets/`, set `AXIOM_DATASET` in `wrangler.toml`,
   deploy, confirm `/health` shows `logs:"axiom"`, fetch one index
   object, and confirm the event lands in Axiom.
3. Create the monitors in `axiom-queries.md`; tune thresholds
   after a week of traffic.
4. Grafana (optional, Axiom monitors do not depend on it):
   un-pause the instance, register its host with the connector,
   add the Axiom datasource, import `grafana-dashboard.json`
   (verify the datasource plugin's target shape at import — the
   template was written without a live instance to test against).

Tests (pure node, fake fetch/console):

```
node --test cloudflare/observability/log.test.mjs
```
