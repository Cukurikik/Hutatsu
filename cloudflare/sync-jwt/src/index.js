/**
 * Hutatsu sync door (Cloudflare C2).
 *
 * Thin authenticated doorway in front of the Supabase sync RPCs (C3).
 * This Worker verifies the caller's Supabase access token locally against
 * the project JWKS, validates the shape/size of a small sync batch, then
 * forwards the caller's OWN JWT to the PostgREST RPC so Postgres RLS /
 * auth.uid() stays the authority. It holds no service-role or secret key:
 * a leaked Worker config opens no user data, only the publishable key the
 * app already ships.
 *
 * Honest limits:
 * - The C3 merge RPCs (sync_push / sync_pull, migration 20261218020000)
 *   are live and wired via SYNC_RPC_PUSH / SYNC_RPC_PULL. If they are
 *   ever unconfigured, authenticated sync calls answer a structured
 *   503 `sync_unavailable` — never a fake ack. Nothing is stored,
 *   queued, or merged here; merge semantics live in Postgres (C3).
 *   No app client calls this door yet; client wiring is C5.
 * - Workers Free CPU is 10 ms/invocation. Batches are therefore capped
 *   small (50 mutations / 256 KB per chunk) and JWKS is cached in the
 *   isolate; the client chunks larger backlogs. If measured CPU proves
 *   too tight, the honest exits are Workers Paid or a Supabase Edge
 *   Function — not silently raising limits here.
 *
 * Auth rules (fail-closed, generic 401 — no reason leaked to the client):
 * - `Authorization: Bearer <JWT>` only, token <= 8 KB.
 * - alg allowlist ES256/RS256 (asymmetric). HS256 legacy shared-secret
 *   tokens and `none` are rejected outright: no shared secret is spread
 *   to Cloudflare. `kid` is required and must exist in the project JWKS.
 * - Signature verified with WebCrypto against the JWK for that kid.
 * - iss exactly `<SUPABASE_URL>/auth/v1`, aud includes `authenticated`,
 *   role claim `authenticated`, exp/iat/nbf checked with 60 s leeway,
 *   sub must be a UUID and is the only identity source: a user_id in the
 *   body that differs from sub is rejected, never trusted.
 * - Tokens are never logged. This file has no logging of headers/bodies.
 *
 * Routes:
 *   GET  /health     bindings + whether sync RPCs are configured
 *   POST /sync/push  { mutations: [...] }        -> RPC p_batch
 *   POST /sync/pull  { since_seq, limit?, collection? } -> RPC args
 * Everything else: 404. Wrong method on a known route: 405.
 *
 * C3 RPC contract (live in Postgres, authenticated-only):
 *   sync_push(p_batch jsonb)  -- { mutations: [...] }, returns jsonb
 *   sync_pull(p_since_seq bigint, p_limit int, p_collection text)
 * Each mutation: { client_mutation_id, collection, item_id,
 *                  base_version?, payload, deleted? } — optimistic
 * base_version merge, idempotent client_mutation_id, tombstones;
 * per-collection semantics beyond fail-closed conflict are an owner
 * decision not yet made, so conflicts are explicit, never silent.
 */

const BUILD = 'c3-1';

const MAX_TOKEN_BYTES = 8192;
const MAX_BODY_BYTES = 256 * 1024;
const MAX_MUTATIONS = 50;
const MAX_MUTATION_BYTES = 32 * 1024;
const MAX_PULL_LIMIT = 100;
const CLOCK_LEEWAY_S = 60;
const JWKS_TTL_MS = 10 * 60 * 1000;
/** Unknown-kid refreshes are rate-limited so random kids cannot turn this
 * Worker into a JWKS fetch amplifier; a legit key rotation is picked up
 * within this window (plus the 10 min TTL), failing closed meanwhile. */
const JWKS_REFRESH_COOLDOWN_MS = 60 * 1000;
const UPSTREAM_TIMEOUT_MS = 10_000;

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const COLLECTION_RE = /^[a-z][a-z0-9_]{0,63}$/;
const RPC_NAME_RE = /^[a-z][a-z0-9_]{0,62}$/;
const ALG_PARAMS = {
  ES256: { name: 'ECDSA', namedCurve: 'P-256', hash: 'SHA-256' },
  RS256: { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
};

function json(status, body, extraHeaders) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json',
      'cache-control': 'no-store',
      ...(extraHeaders || {}),
    },
  });
}

function errorJson(status, code, extra) {
  return json(status, { ok: false, error: code, ...(extra || {}) });
}

/** Project URL + publishable key sanity. A secret/service-role key in a
 * committed var must be refused, not used. */
export function configured(env) {
  if (!env) return false;
  let hostOk = false;
  try {
    const parsed = new URL(env.SUPABASE_URL);
    hostOk =
      parsed.protocol === 'https:' &&
      parsed.hostname.endsWith('.supabase.co') &&
      parsed.pathname === '/';
  } catch {
    hostOk = false;
  }
  const key = env.SUPABASE_ANON_KEY;
  return (
    hostOk &&
    typeof key === 'string' &&
    key.startsWith('sb_publishable_') &&
    key.length > 'sb_publishable_'.length
  );
}

function baseUrl(env) {
  return String(env.SUPABASE_URL).replace(/\/+$/, '');
}

function rpcName(env, which) {
  const name = which === 'push' ? env.SYNC_RPC_PUSH : env.SYNC_RPC_PULL;
  return typeof name === 'string' && RPC_NAME_RE.test(name) ? name : null;
}

function b64urlToBytes(segment) {
  if (!/^[A-Za-z0-9_-]+$/.test(segment)) throw new Error('bad b64url');
  const padded = segment.replace(/-/g, '+').replace(/_/g, '/');
  const pad = padded.length % 4;
  const binary = atob(pad ? padded + '='.repeat(4 - pad) : padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function decodeJsonSegment(segment) {
  const text = new TextDecoder().decode(b64urlToBytes(segment));
  const value = JSON.parse(text);
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new Error('segment not an object');
  }
  return value;
}

/** Isolate-level JWKS cache. Keyed by JWKS URL so tests / a config change
 * never serve another project's keys. */
let jwksCache = { url: null, keys: null, fetchedAt: 0 };

export function _resetJwksCache() {
  jwksCache = { url: null, keys: null, fetchedAt: 0 };
}

async function fetchJwks(url, fetchImpl, now) {
  const res = await fetchImpl(url, {
    headers: { accept: 'application/json' },
    signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
  });
  if (!res.ok) throw new Error('jwks fetch failed');
  const body = await res.json();
  if (!body || !Array.isArray(body.keys) || body.keys.length === 0) {
    throw new Error('jwks empty');
  }
  jwksCache = { url, keys: body.keys, fetchedAt: now };
  return body.keys;
}

async function keyForKid(url, kid, fetchImpl, now) {
  const fresh =
    jwksCache.url === url && now - jwksCache.fetchedAt < JWKS_TTL_MS;
  let keys = fresh ? jwksCache.keys : await fetchJwks(url, fetchImpl, now);
  let jwk = keys.find((k) => k && k.kid === kid);
  if (!jwk && fresh && now - jwksCache.fetchedAt >= JWKS_REFRESH_COOLDOWN_MS) {
    // Possible key rotation: one refresh, then fail closed.
    keys = await fetchJwks(url, fetchImpl, now);
    jwk = keys.find((k) => k && k.kid === kid);
  }
  return jwk || null;
}

/**
 * Verify a Supabase access token. Returns { sub } on success, null on any
 * failure (caller answers a generic 401; reasons stay server-side and are
 * deliberately not logged with the token).
 */
export async function verifyToken(token, env, fetchImpl, nowMs) {
  try {
    if (typeof token !== 'string' || token.length === 0) return null;
    if (new TextEncoder().encode(token).length > MAX_TOKEN_BYTES) return null;
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    const header = decodeJsonSegment(parts[0]);
    const claims = decodeJsonSegment(parts[1]);

    const alg = header.alg;
    if (!Object.prototype.hasOwnProperty.call(ALG_PARAMS, alg)) return null;
    if (header.typ !== undefined && String(header.typ).toUpperCase() !== 'JWT') {
      return null;
    }
    if (typeof header.kid !== 'string' || header.kid.length === 0) return null;

    const nowS = Math.floor(nowMs / 1000);
    if (claims.iss !== `${baseUrl(env)}/auth/v1`) return null;
    const aud = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
    if (!aud.includes('authenticated')) return null;
    if (claims.role !== 'authenticated') return null;
    if (typeof claims.sub !== 'string' || !UUID_RE.test(claims.sub)) return null;
    if (typeof claims.exp !== 'number' || claims.exp <= nowS - CLOCK_LEEWAY_S) {
      return null;
    }
    if (typeof claims.iat !== 'number' || claims.iat > nowS + CLOCK_LEEWAY_S) {
      return null;
    }
    if (
      claims.nbf !== undefined &&
      (typeof claims.nbf !== 'number' || claims.nbf > nowS + CLOCK_LEEWAY_S)
    ) {
      return null;
    }

    const jwksUrl = `${baseUrl(env)}/auth/v1/.well-known/jwks.json`;
    let jwk;
    try {
      jwk = await keyForKid(jwksUrl, header.kid, fetchImpl, nowMs);
    } catch {
      // JWKS unreachable is our outage, not the caller's bad token:
      // fail closed but honest (503, retryable), never a fake 401.
      const err = new Error('jwks_unavailable');
      err.code = 'jwks_unavailable';
      throw err;
    }
    if (!jwk) return null;
    if (jwk.use !== undefined && jwk.use !== 'sig') return null;
    if (jwk.alg !== undefined && jwk.alg !== alg) return null;

    const params = ALG_PARAMS[alg];
    const key = await crypto.subtle.importKey(
      'jwk',
      jwk,
      params.name === 'ECDSA'
        ? { name: 'ECDSA', namedCurve: params.namedCurve }
        : { name: 'RSASSA-PKCS1-v1_5', hash: params.hash },
      false,
      ['verify'],
    );
    const ok = await crypto.subtle.verify(
      params.name === 'ECDSA'
        ? { name: 'ECDSA', hash: params.hash }
        : { name: 'RSASSA-PKCS1-v1_5' },
      key,
      b64urlToBytes(parts[2]),
      new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
    );
    return ok ? { sub: claims.sub } : null;
  } catch (err) {
    if (err && err.code === 'jwks_unavailable') throw err;
    return null;
  }
}

function bearerToken(request) {
  const header = request.headers.get('authorization');
  if (!header) return null;
  const match = /^Bearer ([A-Za-z0-9._-]+)$/.exec(header.trim());
  return match ? match[1] : null;
}

const MAX_UPSTREAM_BYTES = 1024 * 1024;

/** Read a body with a hard byte cap, aborting the stream past the cap so a
 * huge body is never fully buffered in the isolate. Returns null over cap. */
async function readCapped(stream, cap) {
  if (!stream) return '';
  const reader = stream.getReader();
  const chunks = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > cap) {
      await reader.cancel().catch(() => {});
      return null;
    }
    chunks.push(value);
  }
  const merged = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(merged);
}

async function readJsonBody(request) {
  const declared = Number(request.headers.get('content-length'));
  if (Number.isFinite(declared) && declared > MAX_BODY_BYTES) return null;
  const text = await readCapped(request.body, MAX_BODY_BYTES);
  if (!text) return null;
  const value = JSON.parse(text);
  return value && typeof value === 'object' && !Array.isArray(value)
    ? value
    : null;
}

function validMutation(m, sub) {
  if (!m || typeof m !== 'object' || Array.isArray(m)) return false;
  if (m.user_id !== undefined && String(m.user_id).toLowerCase() !== sub.toLowerCase()) return false;
  if (
    typeof m.client_mutation_id !== 'string' ||
    m.client_mutation_id.length < 1 ||
    m.client_mutation_id.length > 128
  ) {
    return false;
  }
  if (typeof m.collection !== 'string' || !COLLECTION_RE.test(m.collection)) {
    return false;
  }
  if (
    typeof m.item_id !== 'string' ||
    m.item_id.length < 1 ||
    m.item_id.length > 256
  ) {
    return false;
  }
  if (
    m.base_version !== undefined &&
    (!Number.isSafeInteger(m.base_version) || m.base_version < 0)
  ) {
    return false;
  }
  if (m.deleted !== undefined && typeof m.deleted !== 'boolean') return false;
  if (!m.deleted && (m.payload === undefined || m.payload === null)) {
    return false;
  }
  return (
    new TextEncoder().encode(JSON.stringify(m)).length <= MAX_MUTATION_BYTES
  );
}

/** Forward to the C3 RPC with the caller's JWT. Upstream bodies are never
 * echoed or logged: only a mapped, structured error reaches the client. */
async function callRpc(env, name, args, token, fetchImpl, which) {
  let res;
  try {
    res = await fetchImpl(`${baseUrl(env)}/rest/v1/rpc/${name}`, {
      method: 'POST',
      headers: {
        apikey: env.SUPABASE_ANON_KEY,
        Authorization: `Bearer ${token}`,
        'content-type': 'application/json',
        accept: 'application/json',
      },
      body: JSON.stringify(args),
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
  } catch {
    return errorJson(502, 'upstream_unreachable');
  }
  const text = await readCapped(res.body, MAX_UPSTREAM_BYTES);
  if (text === null) return errorJson(502, 'upstream_error');
  if (!res.ok) {
    let code = '';
    try {
      code = String(JSON.parse(text).code || '');
    } catch {
      code = '';
    }
    // RPC not created yet (C3 pending) or not granted: honest unavailable,
    // the client keeps its local queue and retries later.
    if (res.status === 404 || code === 'PGRST202' || code === '42501') {
      return errorJson(503, 'sync_unavailable', { reason: 'rpc_not_ready' });
    }
    if (res.status === 401 || res.status === 403) {
      return errorJson(401, 'unauthorized');
    }
    return errorJson(502, 'upstream_error');
  }
  let data;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    return errorJson(502, 'upstream_error');
  }
  // AY1 contract: the RPC object already is the wire shape
  // ({ok:true, results|items, ...} or a structured {ok:false,
  // error} refusal) and the client reads it flat. Wrapping it in
  // {ok:true, data} made every 200 an invalid_response on the
  // client, so the mutation queue never acked. A body outside
  // the contract is an honest, retryable 502 — never a fake ok.
  if (
    !data ||
    typeof data !== 'object' ||
    Array.isArray(data) ||
    typeof data.ok !== 'boolean' ||
    // ok:true must carry the endpoint payload (push results /
    // pull items); ok:false must carry a string error. Anything
    // else is outside the contract: an honest, retryable 502 the
    // client maps to upstream_error, never a fake 200 it can only
    // reject as invalid_response (or worse, ack against).
    (data.ok && which === 'push' && !Array.isArray(data.results)) ||
    (data.ok && which === 'pull' && !Array.isArray(data.items)) ||
    (!data.ok && (typeof data.error !== 'string' || data.error === '')) ||
    // Contradictory shapes the RPC never returns: ok:true carrying an
    // error, or ok:false carrying a payload. Forwarding either lets
    // the client read success and failure at once (jarum review42).
    (data.ok && 'error' in data) ||
    (!data.ok && ('results' in data || 'items' in data))
  ) {
    return errorJson(502, 'upstream_error');
  }
  return json(200, data);
}

export async function handleRequest(request, env, deps) {
  const fetchImpl = (deps && deps.fetch) || fetch;
  const nowMs = deps && deps.now !== undefined ? deps.now : Date.now();
  const url = new URL(request.url);
  const path = url.pathname;

  if (path === '/health') {
    if (request.method !== 'GET') return errorJson(405, 'method_not_allowed');
    const ok = configured(env);
    const rpcConfigured = Boolean(rpcName(env, 'push') && rpcName(env, 'pull'));
    return json(ok ? 200 : 503, {
      ok,
      build: BUILD,
      configured: ok,
      rpc_configured: rpcConfigured,
      // Sync only truly works once C3 RPCs exist AND are configured here.
      sync_available: ok && rpcConfigured,
    });
  }

  if (path !== '/sync/push' && path !== '/sync/pull') {
    return errorJson(404, 'not_found');
  }
  if (request.method !== 'POST') return errorJson(405, 'method_not_allowed');
  if (!configured(env)) {
    return errorJson(503, 'sync_unavailable', { reason: 'not_configured' });
  }

  const contentType = request.headers.get('content-type') || '';
  if (!contentType.toLowerCase().startsWith('application/json')) {
    return errorJson(415, 'unsupported_media_type');
  }
  const token = bearerToken(request);
  if (!token) return errorJson(401, 'unauthorized');
  let auth;
  try {
    auth = await verifyToken(token, env, fetchImpl, nowMs);
  } catch {
    return errorJson(503, 'sync_unavailable', { reason: 'jwks_unavailable' });
  }
  if (!auth) return errorJson(401, 'unauthorized');

  let body;
  try {
    body = await readJsonBody(request);
  } catch {
    body = null;
  }
  if (!body) return errorJson(400, 'invalid_body');
  if (body.user_id !== undefined && String(body.user_id).toLowerCase() !== auth.sub.toLowerCase()) {
    return errorJson(403, 'identity_mismatch');
  }

  const which = path === '/sync/push' ? 'push' : 'pull';
  const name = rpcName(env, which);
  if (!name) {
    // C3 merge RPC not configured yet: structured, honest, retryable.
    // The client must keep its local queue — nothing was accepted.
    return errorJson(503, 'sync_unavailable', {
      reason: 'rpc_not_configured',
    });
  }

  if (which === 'push') {
    const mutations = body.mutations;
    if (!Array.isArray(mutations) || mutations.length === 0) {
      return errorJson(400, 'invalid_batch');
    }
    if (mutations.length > MAX_MUTATIONS) {
      return errorJson(413, 'batch_too_large', {
        max_mutations: MAX_MUTATIONS,
        hint: 'chunk the backlog into smaller batches',
      });
    }
    if (!mutations.every((m) => validMutation(m, auth.sub))) {
      return errorJson(400, 'invalid_mutation');
    }
    const ids = new Set(mutations.map((m) => m.client_mutation_id));
    if (ids.size !== mutations.length) {
      return errorJson(400, 'duplicate_mutation_id');
    }
    return callRpc(env, name, { p_batch: { mutations } }, token, fetchImpl, which);
  }

  const since = body.since_seq;
  const limit = body.limit === undefined ? 50 : body.limit;
  const collection = body.collection === undefined ? null : body.collection;
  if (!Number.isSafeInteger(since) || since < 0) {
    return errorJson(400, 'invalid_cursor');
  }
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > MAX_PULL_LIMIT) {
    return errorJson(400, 'invalid_limit', { max_limit: MAX_PULL_LIMIT });
  }
  if (
    collection !== null &&
    (typeof collection !== 'string' || !COLLECTION_RE.test(collection))
  ) {
    return errorJson(400, 'invalid_collection');
  }
  return callRpc(
    env,
    name,
    { p_since_seq: since, p_limit: limit, p_collection: collection },
    token,
    fetchImpl,
    which,
  );
}

export default {
  fetch(request, env) {
    return handleRequest(request, env);
  },
};
