/**
 * Hutatsu Supabase keep-alive (Cloudflare C1).
 *
 * A Cron Trigger calls the `keepalive_ping` RPC on the owner's Supabase
 * project a few times a day, so the free-tier project sees real database
 * activity even in a quiet week. Honest limit: this reduces the chance of
 * the free-tier inactivity pause, it is NOT a guarantee — only a paid plan
 * guarantees the project never pauses.
 *
 * The RPC (supabase/migrations/20261218000000_keepalive_ping.sql) touches a
 * single-row state table and only writes when the last ping is over an hour
 * old. It also requires a secret token whose SHA-256 hash lives in that
 * private table: the publishable key is public by design (it ships in the
 * app), so without the token anyone could hammer the RPC and drain the
 * free-tier quota the keep-alive exists to protect. The token itself lives
 * only as a Worker secret (`wrangler secret put KEEPALIVE_TOKEN`), never in
 * this repo. The RPC returns only the last-ping timestamp; no user data is
 * readable through it.
 *
 * Bindings (see wrangler.toml):
 *   SUPABASE_URL       var — project URL
 *   SUPABASE_ANON_KEY  var — publishable key, same one the app ships;
 *                      row-level security is what protects the data.
 *   KEEPALIVE_TOKEN    secret — shared secret for the RPC, see above.
 *
 * There is deliberately no HTTP trigger: /health only reports whether the
 * bindings are present (503 when they are not, so an uptime monitor goes
 * red instead of staying green on a broken Worker), it never pings. Only
 * the cron schedule pings.
 */

/** Bumped by hand when the Worker changes, so /health can prove which code
 *  is actually serving. */
const BUILD = 'c1-3';

/** A ping that hangs must fail the cron invocation visibly instead of
 *  sitting until Cloudflare kills it. */
const TIMEOUT_MS = 10_000;

/** After a successful ping the stored timestamp is at most an hour old
 *  (the RPC writes when it is older than that). Anything older means the
 *  ping did not actually record — fail loudly instead of logging "ok".
 *  A timestamp in the future means clock skew or a hand-edited row. */
const MAX_PING_AGE_MS = 65 * 60 * 1000;
const MAX_PING_FUTURE_MS = 5 * 60 * 1000;

function configured(env) {
  if (!env) return false;
  let hostOk = false;
  try {
    const parsed = new URL(env.SUPABASE_URL);
    hostOk =
      parsed.protocol === 'https:' &&
      parsed.hostname.endsWith('.supabase.co');
  } catch {
    hostOk = false;
  }
  const key = env.SUPABASE_ANON_KEY;
  // Publishable key only. A secret/service-role key must never sit in a
  // plain var that gets committed to a public repo — refuse it outright.
  // Legacy JWT keys (eyJ...) are refused too: anon and service_role JWTs
  // share that prefix, and the app ships a publishable key.
  const keyOk =
    typeof key === 'string' &&
    key.startsWith('sb_publishable_') &&
    key.length >= 20;
  const tokenOk =
    typeof env.KEEPALIVE_TOKEN === 'string' && env.KEEPALIVE_TOKEN.length >= 32;
  return hostOk && keyOk && tokenOk;
}

/**
 * One keep-alive ping. Throws on missing bindings, network failure, a
 * non-2xx answer, or a result that does not prove a fresh ping was
 * recorded, so the cron invocation is marked failed in the dashboard
 * instead of silently doing nothing for weeks.
 */
export async function ping(env, fetchFn = fetch, nowMs = Date.now()) {
  if (!configured(env)) {
    throw new Error(
      'keepalive not configured: SUPABASE_URL / SUPABASE_ANON_KEY / KEEPALIVE_TOKEN missing or invalid',
    );
  }
  const base = env.SUPABASE_URL.replace(/\/+$/, '');
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  let result;
  try {
    const response = await fetchFn(`${base}/rest/v1/rpc/keepalive_ping`, {
      method: 'POST',
      headers: {
        apikey: env.SUPABASE_ANON_KEY,
        Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ p_token: env.KEEPALIVE_TOKEN }),
      signal: controller.signal,
    });
    if (!response.ok) {
      throw new Error(`keepalive ping failed: HTTP ${response.status}`);
    }
    result = await response.json();
  } finally {
    clearTimeout(timer);
  }
  const ts = typeof result === 'string' ? Date.parse(result) : NaN;
  if (Number.isNaN(ts)) {
    throw new Error('keepalive ping failed: no timestamp recorded (bad token or missing state row)');
  }
  if (ts - nowMs > MAX_PING_FUTURE_MS) {
    throw new Error('keepalive ping failed: recorded timestamp is in the future');
  }
  if (nowMs - ts > MAX_PING_AGE_MS) {
    throw new Error('keepalive ping failed: recorded timestamp is stale');
  }
  return result;
}

export default {
  async scheduled(event, env, ctx) {
    const lastPing = await ping(env);
    console.log(`keepalive ok cron=${event.cron} last_ping_at=${lastPing}`);
  },

  async fetch(request, env) {
    const url = new URL(request.url);
    if (
      (request.method === 'GET' || request.method === 'HEAD') &&
      url.pathname === '/health'
    ) {
      const ok = configured(env);
      return Response.json(
        { ok, build: BUILD, configured: ok },
        { status: ok ? 200 : 503, headers: { 'Cache-Control': 'no-store' } },
      );
    }
    return new Response('not found', { status: 404 });
  },
};
