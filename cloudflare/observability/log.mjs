/**
 * Hutatsu Worker observability (BE9): one structured event per
 * request, emitted to Workers Logs (console) and, when configured,
 * to an Axiom dataset for the abuse/operations dashboard.
 *
 * Privacy by construction — an event NEVER carries:
 *   - the raw client IP (only an HMAC fingerprint, and only when
 *     the LOG_IP_SALT secret is set; no salt = no fingerprint),
 *   - request/response headers, cookies, or credentials,
 *   - the query string (callers can put anything in it),
 *   - an unvalidated path (scan junk can embed personal data; the
 *     worker passes a key only after its own allowlist accepted it),
 *   - the user agent.
 * What it does carry is what abuse triage needs: worker/build,
 * route class, method, status, transform outcome, duration,
 * country/colo/ASN from Cloudflare's own request metadata, and the
 * optional salted IP fingerprint so repeat offenders can be counted
 * without storing addresses.
 *
 * Serving must never depend on logging: emit() is fire-and-forget
 * via ctx.waitUntil, bounded by a short timeout, and swallows every
 * sink failure (one console.warn marker, no retry storm). The Axiom
 * token is a Worker secret (wrangler secret put AXIOM_TOKEN); it is
 * only ever sent to the two official Axiom edge hosts below — the
 * edge var is allowlist-checked so a tampered var cannot exfiltrate
 * the token to an arbitrary host.
 *
 * Sampling controls ingest cost: errors, health, index/release and
 * invalid-scan traffic are always kept (that is the abuse signal);
 * plain successful asset serves are sampled at LOG_SUCCESS_SAMPLE
 * (default 0.1) and the event records sampleRate so dashboards can
 * extrapolate instead of under-counting silently. A per-isolate
 * cap (LOG_MAX_PER_MIN, default 600) bounds the sink leg so an
 * abuse flood cannot turn into a log-ingest flood; excess events
 * still reach console at most once per window as a dropped marker.
 */

export const AXIOM_EDGE_HOSTS = new Set([
  'us-east-1.aws.edge.axiom.co',
  'eu-central-1.aws.edge.axiom.co',
]);

const DATASET_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const ALWAYS_KEEP_ROUTES = new Set(['health', 'index', 'release', 'invalid']);
const SINK_TIMEOUT_MS = 2000;

/** Parse/clamp the success sample rate; garbage falls back to 0.1. */
export function sampleRateFor(env) {
  const raw = env && env.LOG_SUCCESS_SAMPLE;
  if (raw === undefined || raw === null || raw === '') return 0.1;
  const n = Number(raw);
  if (!Number.isFinite(n)) return 0.1;
  return Math.min(1, Math.max(0, n));
}

/** True when this request class must never be sampled away. */
export function alwaysKeep(routeClass, status) {
  return status >= 400 || ALWAYS_KEEP_ROUTES.has(routeClass);
}

/**
 * Axiom sink configuration, or null for console-only mode.
 * Console-only is the safe default: no dataset/token configured
 * means no network call and no behaviour change for the door.
 */
export function axiomSink(env) {
  if (!env) return null;
  const token = typeof env.AXIOM_TOKEN === 'string' ? env.AXIOM_TOKEN : '';
  const dataset = typeof env.AXIOM_DATASET === 'string' ? env.AXIOM_DATASET : '';
  if (!token || !DATASET_RE.test(dataset)) return null;
  let edge = 'https://us-east-1.aws.edge.axiom.co';
  if (typeof env.AXIOM_EDGE === 'string' && env.AXIOM_EDGE) {
    let host = null;
    try {
      const u = new URL(env.AXIOM_EDGE);
      if (u.protocol === 'https:') host = u.hostname;
    } catch {
      host = null;
    }
    if (!host || !AXIOM_EDGE_HOSTS.has(host)) return null;
    edge = `https://${host}`;
  }
  return { token, dataset, url: `${edge}/v1/ingest/${dataset}` };
}

/** 'axiom' when the sink is fully configured, else 'console-only'. */
export function logMode(env) {
  return axiomSink(env) ? 'axiom' : 'console-only';
}

/**
 * Salted IP fingerprint (HMAC-SHA256, 16 hex chars), or null.
 * Requires BOTH a Cloudflare-set connecting IP and the LOG_IP_SALT
 * secret: without a secret salt an IPv4 hash is brute-forceable, so
 * the fingerprint simply does not exist until the owner sets one.
 * X-Forwarded-For is never trusted (caller-controlled).
 */
export async function ipFingerprint(request, env) {
  const salt = env && typeof env.LOG_IP_SALT === 'string' ? env.LOG_IP_SALT : '';
  const ip = request && request.headers
    ? request.headers.get('CF-Connecting-IP')
    : null;
  if (!salt || !ip) return null;
  try {
    const key = await crypto.subtle.importKey(
      'raw',
      new TextEncoder().encode(salt),
      { name: 'HMAC', hash: 'SHA-256' },
      false,
      ['sign'],
    );
    const sig = await crypto.subtle.sign(
      'HMAC',
      key,
      new TextEncoder().encode(String(ip)),
    );
    return [...new Uint8Array(sig)]
      .slice(0, 8)
      .map((b) => b.toString(16).padStart(2, '0'))
      .join('');
  } catch {
    return null;
  }
}

/**
 * Build the structured event. `key` must already be allowlist-
 * validated by the calling worker (or null); it is length-capped
 * here as a second line of defence.
 */
export function buildEvent({
  worker,
  build,
  request,
  response,
  routeClass,
  key = null,
  durationMs = null,
  sampleRate = 1,
  ipHash = null,
  now = new Date(),
}) {
  const cf = (request && request.cf) || {};
  const event = {
    _time: now.toISOString(),
    event: 'worker_request',
    worker: String(worker || 'unknown'),
    build: String(build || 'unknown'),
    routeClass: String(routeClass || 'invalid'),
    method: String((request && request.method) || 'GET'),
    status: response ? response.status : 0,
    sampleRate,
  };
  if (key && typeof key === 'string' && key.length <= 512) event.key = key;
  const transform = response && response.headers
    ? response.headers.get('X-Hutatsu-Transform')
    : null;
  if (transform) event.transform = String(transform).slice(0, 32);
  const retryAfter = response && response.headers
    ? response.headers.get('Retry-After')
    : null;
  if (retryAfter) event.retryAfter = String(retryAfter).slice(0, 16);
  if (typeof durationMs === 'number' && Number.isFinite(durationMs)) {
    event.durationMs = Math.max(0, Math.round(durationMs));
  }
  if (typeof cf.country === 'string' && cf.country) {
    event.country = cf.country.slice(0, 8);
  }
  if (typeof cf.colo === 'string' && cf.colo) event.colo = cf.colo.slice(0, 8);
  if (typeof cf.asn === 'number' && Number.isFinite(cf.asn)) event.asn = cf.asn;
  if (ipHash) event.ipHash = ipHash;
  return event;
}

/**
 * Emit one event: always to console (Workers Logs), plus Axiom
 * when configured. Returns true when the event was kept (not
 * sampled away). Never throws, never blocks the response: the
 * network leg rides ctx.waitUntil when available.
 */
// Per-isolate sink budget window (module state; isolates are
// short-lived and per-location, so this is a flood bound, not
// exact accounting — same honesty as the rate limiter).
let sinkWindowStart = 0;
let sinkWindowCount = 0;
let sinkDroppedMarkerSent = false;

export function sinkCapFor(env) {
  const n = Number(env && env.LOG_MAX_PER_MIN);
  if (!Number.isFinite(n) || n <= 0) return 600;
  return Math.min(6000, Math.max(60, Math.floor(n)));
}

export function emit(env, ctx, event, {
  fetchImpl = fetch,
  random = Math.random,
  forceKeep = false,
  nowMs = Date.now(),
} = {}) {
  try {
    if (!forceKeep && !alwaysKeep(event.routeClass, event.status)) {
      const rate = typeof event.sampleRate === 'number' ? event.sampleRate : 0.1;
      if (random() >= rate) return false;
    }
    if (nowMs - sinkWindowStart >= 60000) {
      sinkWindowStart = nowMs;
      sinkWindowCount = 0;
      sinkDroppedMarkerSent = false;
    }
    sinkWindowCount += 1;
    if (sinkWindowCount > sinkCapFor(env)) {
      if (!sinkDroppedMarkerSent) {
        sinkDroppedMarkerSent = true;
        console.warn(JSON.stringify({
          event: 'log_sink_capped',
          capPerMin: sinkCapFor(env),
        }));
      }
      return false;
    }
    console.log(JSON.stringify(event));
    const sink = axiomSink(env);
    if (!sink) return true;
    const send = (async () => {
      try {
        const res = await fetchImpl(sink.url, {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${sink.token}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify([event]),
          signal: AbortSignal.timeout(SINK_TIMEOUT_MS),
        });
        if (!res || !res.ok) {
          console.warn(JSON.stringify({
            event: 'log_sink_failed',
            sink: 'axiom',
            status: res ? res.status : 0,
          }));
        }
      } catch {
        console.warn(JSON.stringify({ event: 'log_sink_failed', sink: 'axiom', status: 0 }));
      }
    })();
    if (ctx && typeof ctx.waitUntil === 'function') ctx.waitUntil(send);
    return true;
  } catch {
    return false;
  }
}

/**
 * Wrap a worker fetch handler with observability. `classify(url,
 * response)` returns { routeClass, key } — key only when the
 * worker's own allowlist accepted the path. Classification or
 * logging failures never change the response.
 */
export function observe(workerName, build, handler, classify) {
  return async function observedFetch(request, env, ctx) {
    const started = Date.now();
    const response = await handler(request, env, ctx);
    // The whole logging leg (fingerprint crypto included) rides
    // waitUntil: the response is never delayed by observability.
    const task = (async () => {
      try {
        const url = new URL(request.url);
        const { routeClass, key } = classify(url, response) || {};
        const keep = alwaysKeep(routeClass, response.status);
        const rate = keep ? 1 : sampleRateFor(env);
        if (!keep && Math.random() >= rate) return;
        const ipHash = await ipFingerprint(request, env);
        emit(env, ctx, buildEvent({
          worker: workerName,
          build,
          request,
          response,
          routeClass,
          key: key || null,
          durationMs: Date.now() - started,
          sampleRate: rate,
          ipHash,
        }), { forceKeep: true });
      } catch {
        // Observability must never break the door.
      }
    })();
    if (ctx && typeof ctx.waitUntil === 'function') ctx.waitUntil(task);
    return response;
  };
}
