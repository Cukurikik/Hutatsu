/**
 * Hutatsu public assets door (Cloudflare C6: R2 + Images).
 *
 * Serves ONLY Hutatsu's own public assets from the R2 bucket
 * `hutatsu-public-assets`: landing/OG images, extension icons + index,
 * release.json mirror, placeholder covers. Nothing user-bound ever
 * lives here — avatars and user data stay in Supabase (RLS-bound),
 * and external covers are NOT mass-mirrored (copyright + staleness +
 * the 10 GB free tier). See README.md for the runbook.
 *
 * Honest degradation: R2 is the one Cloudflare product that BILLS
 * past its free tier instead of pausing, so this Worker refuses to
 * serve (503, configured:false) until BOTH the R2 binding exists AND
 * BILLING_ALERT_CONFIRMED="true" proves a billing alert is enabled
 * (verified live 2026-12-18: Default budget alert, $10 threshold,
 * email mechanism, enabled — see README).
 *
 * No zone exists on this account (0 zones; skom.id is in another
 * account), so there is no R2 custom domain and no /cdn-cgi/image/
 * endpoint. The lawful path is this Worker + a PRIVATE R2 binding
 * (the bucket is never opened via r2.dev) + the Images binding for
 * transforms: at most two fixed variants (w320, w640), output
 * format negotiated from Accept (avif > webp > jpeg — the binding
 * has no format=auto), own raster assets only. Free tier is 5,000
 * unique transforms/month; past it transforms error (9422) and this
 * Worker falls back to the original bytes instead of failing.
 * Transforming every external cover would blow the quota mid-month,
 * which is why variants for anything but allowlisted own assets are
 * impossible here.
 *
 * Representation honesty: original, transformed variant, and
 * fallback-original are three different representations and never
 * share validators or cache policy. A fallback (original bytes
 * served for a ?v= URL) carries a `-fallback` ETag and a short
 * must-revalidate cache — never the variant ETag, never immutable —
 * so a transient transform outage cannot poison a year-long cache
 * entry with untransformed bytes. HEAD and 304 report the
 * representation they actually describe (see serveAsset).
 *
 * Bindings (see wrangler.toml):
 *   ASSETS                  R2 bucket binding (hutatsu-public-assets)
 *   IMAGES                  Images binding (transforms; optional —
 *                           absent = originals with fallback header)
 *   RATE_LIMITER            Workers Rate Limiting binding (required —
 *                           absent = 503, see anti-abuse below)
 *   BILLING_ALERT_CONFIRMED var — must be exactly "true" to serve
 *
 * Anti-abuse (B14): this is a public, unauthenticated door in front
 * of a bucket that BILLS past its free tier and a transform quota
 * (5,000 unique/month), so every request — asset, index JSON,
 * health, wrong method, off-allowlist scan — is counted against a
 * per-client-IP budget BEFORE any R2/Images work, weighted by cost
 * class (see RATE_LIMIT_DELTAS). Over budget answers 429 with
 * Retry-After; the app already honours that (index fetch stops,
 * including mirrors, and the retry scheduler persists the
 * cooldown). The limiter is fail-closed like the billing gate: no
 * binding, or a limiter error, means 503 instead of silently
 * serving an unprotected billable bucket. The binding counts per
 * Cloudflare location and is approximate by design — it caps
 * floods, it is not exact accounting. Client identity is
 * CF-Connecting-IP only (set/overwritten by Cloudflare, not
 * spoofable through it); X-Forwarded-For is never trusted, and
 * there is no secret in the client to steal — the door is public
 * by design, the budget is the protection.
 *   AXIOM_DATASET/AXIOM_EDGE/LOG_SUCCESS_SAMPLE vars + AXIOM_TOKEN/
 *   LOG_IP_SALT secrets — optional observability (BE9, see
 *   cloudflare/observability/README.md); unset = console-only logs,
 *   serving unchanged. /health reports the mode, never a secret.
 */

import { logMode, observe } from '../../observability/log.mjs';

const BUILD = 'c6-3-be9-1';

/** The only key prefixes that may ever be served. No listing, no
 *  other prefixes — a stray private object in the bucket stays
 *  unreachable through this door. */
export const ALLOWED_PREFIXES = [
  'og/',
  'icons/',
  'ext-index/',
  'release/',
  'placeholder/',
];

/** Extension -> Content-Type. The type is derived from the key,
 *  never trusted from stored metadata alone (see stored-type check
 *  in serveAsset). Anything not listed is refused. */
const CONTENT_TYPES = {
  png: 'image/png',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  webp: 'image/webp',
  avif: 'image/avif',
  gif: 'image/gif',
  svg: 'image/svg+xml',
  ico: 'image/x-icon',
  json: 'application/json',
};

/** JSON belongs to the machine-readable prefixes; images to the
 *  visual ones. An .html/.js upload can never be served at all. */
const JSON_PREFIXES = ['ext-index/', 'release/'];

/** The only transform variants that exist. Fixed widths keep the
 *  unique-transform count bounded (5,000/month free). */
export const VARIANTS = { w320: 320, w640: 640 };
/** Raster formats worth transforming; svg/ico/gif/json serve as-is. */
const TRANSFORMABLE = new Set(['png', 'jpg', 'jpeg', 'webp', 'avif']);

/** A public asset bigger than this is a publishing mistake, not a
 *  cover/OG/index — refuse instead of streaming it. */
const MAX_ASSET_BYTES = 25 * 1024 * 1024;

/** Key charset: plain ASCII path segments. No %-encoding at all, so
 *  encoded traversal (%2e%2e, %2f, %5c, double-encoded %252e) has
 *  nothing to decode into — it is simply refused. */
const KEY_RE = /^[A-Za-z0-9][A-Za-z0-9._/-]*$/;

/** Rate-limit window; must match [ratelimits.simple] in
 *  wrangler.toml (period may only be 10 or 60). Retry-After on a
 *  429 names this whole window: the binding reports no remaining
 *  budget or reset instant, so nothing finer is claimed. */
export const RATE_LIMIT_PERIOD_SECONDS = 60;

/** Cost weights against the per-IP budget (600/window in
 *  wrangler.toml). Plain assets are cheap and bursty (icon grids),
 *  so they cost 1. Transform variants burn the monthly unique-
 *  transform quota and CPU, index/release JSON is the machine API
 *  a well-behaved app fetches a few times a day (its own retry
 *  backoff starts at a minute), health is for monitors, and wrong
 *  methods / off-allowlist scans are pure flood — those classes
 *  drain the same budget 5-60x faster (weights stay modest
 *  because IPs are shared via NAT: a screen of variant icons
 *  must fit easily inside one window), so an abuser throttles
 *  their own plain-asset access too. */
export const RATE_LIMIT_DELTAS = {
  asset: 1,
  variant: 5,
  index: 20,
  health: 60,
  invalid: 20,
};

/** Budget key: the Cloudflare-set client IP, strictly shaped.
 *  Anything else (missing, oversized, non-IP characters) shares
 *  one 'unknown' bucket instead of minting fresh budgets per
 *  forged header value. */
export function rateLimitKey(request) {
  const ip = request.headers.get('CF-Connecting-IP');
  if (typeof ip !== 'string') return 'unknown';
  const trimmed = ip.trim();
  if (trimmed.length === 0 || trimmed.length > 45) return 'unknown';
  if (!/^[0-9a-fA-F:.]+$/.test(trimmed)) return 'unknown';
  return trimmed.toLowerCase();
}

/** Cost class from method/path/query alone — no R2 work, so even
 *  refused requests are counted before they can flood. */
export function rateLimitDelta(request, url) {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return RATE_LIMIT_DELTAS.invalid;
  }
  if (url.pathname === '/health') return RATE_LIMIT_DELTAS.health;
  if (
    url.pathname.startsWith('/ext-index/') ||
    url.pathname.startsWith('/release/')
  ) {
    return RATE_LIMIT_DELTAS.index;
  }
  // Invalid before variant: a scan must not drain slower just
  // by adding ?v= to an off-allowlist path.
  if (!validateKey(url.pathname)) return RATE_LIMIT_DELTAS.invalid;
  if (url.searchParams.has('v')) return RATE_LIMIT_DELTAS.variant;
  return RATE_LIMIT_DELTAS.asset;
}

export function hasRateLimiter(env) {
  return Boolean(
    env &&
      env.RATE_LIMITER &&
      typeof env.RATE_LIMITER.limit === 'function',
  );
}

/** Null = within budget, proceed. Otherwise the 429/503 response
 *  to return. Fail-closed: a limiter that throws or answers
 *  nonsense is 503 + Retry-After, never a silent pass. */
async function checkRateLimit(request, env, url) {
  let result;
  try {
    result = await env.RATE_LIMITER.limit({
      key: rateLimitKey(request),
      delta: rateLimitDelta(request, url),
    });
  } catch {
    return json(
      { error: 'rate_limiter_unavailable' },
      503,
      { 'Retry-After': String(RATE_LIMIT_PERIOD_SECONDS) },
    );
  }
  if (result && result.success === true) return null;
  if (result && result.success === false) {
    return json(
      {
        error: 'rate_limited',
        retryAfterSeconds: RATE_LIMIT_PERIOD_SECONDS,
      },
      429,
      { 'Retry-After': String(RATE_LIMIT_PERIOD_SECONDS) },
    );
  }
  return json(
    { error: 'rate_limiter_unavailable' },
    503,
    { 'Retry-After': String(RATE_LIMIT_PERIOD_SECONDS) },
  );
}

function json(body, status, extraHeaders = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
      ...extraHeaders,
    },
  });
}

/**
 * Validate a request pathname into an R2 key, or return null.
 * Rejects: backslash (raw or encoded), any %-encoding, control
 * chars, empty segments (//), dot segments (. / ..), trailing
 * slash, non-allowlisted prefix, non-allowlisted extension, and
 * image/json prefix mismatches.
 */
export function validateKey(pathname) {
  if (typeof pathname !== 'string' || !pathname.startsWith('/')) return null;
  const key = pathname.slice(1);
  if (key.length === 0 || key.length > 512) return null;
  if (key.includes('\\') || key.includes('%')) return null;
  if (!KEY_RE.test(key)) return null;
  if (key.endsWith('/') || key.includes('//')) return null;
  for (const segment of key.split('/')) {
    if (segment === '.' || segment === '..' || segment.startsWith('.')) {
      return null;
    }
  }
  const prefix = ALLOWED_PREFIXES.find((p) => key.startsWith(p));
  if (!prefix) return null;
  const rest = key.slice(prefix.length);
  if (rest.length === 0) return null;
  const dot = key.lastIndexOf('.');
  if (dot <= key.lastIndexOf('/')) return null;
  const ext = key.slice(dot + 1).toLowerCase();
  if (!(ext in CONTENT_TYPES)) return null;
  const isJson = ext === 'json';
  if (isJson !== JSON_PREFIXES.includes(prefix)) return null;
  return { key, prefix, ext, contentType: CONTENT_TYPES[ext] };
}

/** Versioned file names (…-v3.png, …/v3/…, …-<8+ hex>.png,
 *  …-1.2.3.json) may be cached forever; everything else gets a
 *  short, revalidatable cache so a republish is seen quickly. */
export function isVersioned(key) {
  return (
    /[-_/]v\d+([._/-]|$)/.test(key) ||
    /[-_][0-9a-f]{8,}\.[a-z0-9]+$/i.test(key) ||
    /[-_]\d+\.\d+\.\d+\.[a-z0-9]+$/i.test(key)
  );
}

export function cacheControlFor(key, ext) {
  if (isVersioned(key)) return 'public, max-age=31536000, immutable';
  if (ext === 'json') return 'public, max-age=300, must-revalidate';
  return 'public, max-age=3600, must-revalidate';
}

/** Fallback bytes (original served for a ?v= URL because the Images
 *  binding is absent or the transform failed) are a degraded,
 *  hopefully transient representation: cache them only briefly and
 *  always revalidate, so recovery to the real variant is seen in
 *  about a minute instead of being masked by an immutable entry. */
export const FALLBACK_CACHE_CONTROL = 'public, max-age=60, must-revalidate';

/** Output format negotiated from Accept (the Images binding has no
 *  format=auto): avif when the client accepts it, else webp, else
 *  jpeg. Deterministic, so variant+format combos stay bounded.
 *  An explicit `q=0` means "not acceptable" and is honoured — a
 *  client that refuses avif must not be served avif just because
 *  the substring appears in its Accept header. Wildcards alone do
 *  not opt into avif/webp (a bare wildcard keeps getting jpeg). */
export function chooseOutputFormat(accept) {
  const quality = new Map();
  for (const part of String(accept || '').toLowerCase().split(',')) {
    const [type, ...params] = part.split(';').map((s) => s.trim());
    if (!type || quality.has(type)) continue;
    let q = 1;
    for (const param of params) {
      const m = /^q=([0-9]*\.?[0-9]+)$/.exec(param);
      if (m) q = Number(m[1]);
    }
    quality.set(type, q);
  }
  if (quality.get('image/avif') > 0) return 'image/avif';
  if (quality.get('image/webp') > 0) return 'image/webp';
  return 'image/jpeg';
}

/** Derive a representation ETag from the object's own ETag:
 *  `"abc"` + `w320-webp` -> `"abc-w320-webp"`, + `fallback` ->
 *  `"abc-fallback"`. Distinct representations, distinct validators. */
function etagWithSuffix(baseEtag, suffix) {
  if (!baseEtag) return null;
  return baseEtag.endsWith('"')
    ? `${baseEtag.slice(0, -1)}-${suffix}"`
    : `${baseEtag}-${suffix}`;
}

export function configured(env) {
  return Boolean(
    env &&
      env.ASSETS &&
      typeof env.ASSETS.get === 'function' &&
      typeof env.ASSETS.head === 'function' &&
      hasRateLimiter(env) &&
      env.BILLING_ALERT_CONFIRMED === 'true',
  );
}

function health(env) {
  const ok = configured(env);
  return json(
    {
      ok,
      configured: ok,
      build: BUILD,
      bucket: env && env.ASSETS ? 'bound' : 'unbound',
      billingAlertConfirmed:
        Boolean(env) && env.BILLING_ALERT_CONFIRMED === 'true',
      images:
        env && env.IMAGES && typeof env.IMAGES.input === 'function'
          ? 'binding'
          : 'fallback-original',
      rateLimit: hasRateLimiter(env) ? 'binding' : 'unbound',
      logs: logMode(env),
    },
    ok ? 200 : 503,
  );
}

async function serveAsset(request, env, url) {
  const parsed = validateKey(url.pathname);
  if (!parsed) return json({ error: 'not_found' }, 404);
  const { key, ext, contentType } = parsed;

  // Only ?v=w320|w640 may ride along; any other query is refused so
  // cache keys and transform counts cannot be fragmented by callers.
  let variant = null;
  for (const [name, value] of url.searchParams) {
    if (name !== 'v' || variant !== null) {
      return json({ error: 'bad_query' }, 400);
    }
    variant = value;
  }
  if (variant !== null) {
    if (!(variant in VARIANTS)) return json({ error: 'bad_variant' }, 400);
    if (!TRANSFORMABLE.has(ext)) {
      return json({ error: 'variant_not_applicable' }, 400);
    }
  }

  let object;
  try {
    object =
      request.method === 'HEAD'
        ? await env.ASSETS.head(key)
        : await env.ASSETS.get(key);
  } catch {
    return json({ error: 'storage_unavailable' }, 502);
  }
  if (!object) return json({ error: 'not_found' }, 404);
  if (typeof object.size === 'number' && object.size > MAX_ASSET_BYTES) {
    return json({ error: 'asset_too_large' }, 502);
  }
  // Stored metadata must agree with the allowlisted type derived
  // from the key; a mislabelled upload (e.g. HTML stored as .png)
  // is refused rather than sniffed into something executable.
  const stored =
    object.httpMetadata && object.httpMetadata.contentType
      ? String(object.httpMetadata.contentType).split(';')[0].trim().toLowerCase()
      : null;
  if (stored && stored !== contentType) {
    // image/jpg is a common alias writers use for JPEG.
    if (!(contentType === 'image/jpeg' && stored === 'image/jpg')) {
      return json({ error: 'content_type_mismatch' }, 502);
    }
  }

  const baseEtag = object.httpEtag || (object.etag ? `"${object.etag}"` : null);
  const format = variant !== null
    ? chooseOutputFormat(request.headers.get('Accept'))
    : null;
  const hasImages = Boolean(
    env.IMAGES && typeof env.IMAGES.input === 'function',
  );

  // Three representations, three identities. The variant ETag names
  // transformed bytes in one negotiated format; the fallback ETag
  // names original bytes served for a ?v= URL. They must never be
  // conflated: answering a fallback under the variant ETag (with
  // immutable caching on versioned names) would pin untransformed
  // bytes in caches for a year and make later 304s lie.
  const variantEtag = variant !== null
    ? etagWithSuffix(baseEtag, `${variant}-${format.split('/')[1]}`)
    : null;
  const fallbackEtag = variant !== null
    ? etagWithSuffix(baseEtag, 'fallback')
    : null;
  // The representation a GET would produce, as far as is knowable
  // before actually transforming: without the Images binding a
  // variant request is certainly a fallback; with it, the variant
  // is expected and a transform failure is handled below.
  const expected = variant === null
    ? 'original'
    : hasImages
      ? 'variant'
      : 'fallback';
  const etagFor = (kind) =>
    kind === 'variant' ? variantEtag : kind === 'fallback' ? fallbackEtag : baseEtag;
  const headersFor = (kind) => {
    const headers = {
      'Content-Type': kind === 'variant' ? format : contentType,
      'Cache-Control': kind === 'fallback'
        ? FALLBACK_CACHE_CONTROL
        : cacheControlFor(key, ext),
      // CORS-JUSTIFIED: public, unauthenticated, GET/HEAD-only assets
      // behind a prefix allowlist + per-IP rate limiter; no cookies, no
      // credentials, nothing user-bound is served here. Wildcard is the
      // point of a public asset door (site/app/web all read it).
      'Access-Control-Allow-Origin': '*',
      'X-Content-Type-Options': 'nosniff',
      'X-Hutatsu-Transform': kind === 'variant'
        ? variant
        : kind === 'fallback'
          ? 'fallback-original'
          : 'original',
      Vary: 'Accept',
    };
    if (ext === 'svg') {
      // SVG is XML that can carry script; served from our own door it
      // must never execute in this origin.
      headers['Content-Security-Policy'] = "default-src 'none'; sandbox";
    }
    const etag = etagFor(kind);
    if (etag) headers.ETag = etag;
    return headers;
  };

  const ifNoneMatch = request.headers.get('If-None-Match');
  const validatorMatches = (candidate) => {
    if (!candidate || !ifNoneMatch) return false;
    // Weak comparison, as If-None-Match requires; `*` matches any
    // current representation of an existing resource.
    const wanted = candidate.replace(/^W\//, '');
    return ifNoneMatch
      .split(',')
      .map((s) => s.trim().replace(/^W\//, ''))
      .some((s) => s === '*' || s === wanted);
  };
  // A 304 describes the representation its ETag names, so its
  // Content-Type / transform / cache headers come from that same
  // representation — a variant 304 must not claim original bytes.
  if (validatorMatches(etagFor(expected))) {
    return new Response(null, { status: 304, headers: headersFor(expected) });
  }
  if (request.method === 'HEAD') {
    // Never burn a transform on HEAD; report the representation a
    // GET would produce. Without the Images binding that is the
    // fallback (original type/ETag, short cache), not the variant.
    const headers = headersFor(expected);
    if (expected !== 'variant' && typeof object.size === 'number') {
      headers['Content-Length'] = String(object.size);
    }
    return new Response(null, { status: 200, headers });
  }

  if (variant !== null && hasImages) {
    // Tee the body so a failed transform (quota 9422, bad input)
    // can still fall back to the untouched original bytes.
    let original = object.body ?? null;
    let input = original;
    if (original && typeof original.tee === 'function') {
      [input, original] = original.tee();
    }
    try {
      const result = await env.IMAGES.input(input)
        .transform({ width: VARIANTS[variant] })
        .output({ format });
      const transformed = result.response({ headers: headersFor('variant') });
      if (transformed.ok) return transformed;
    } catch {
      // fall through to original bytes
    }
    // Degraded representation: original bytes under the fallback
    // ETag with a short revalidatable cache — never the variant
    // ETag, never immutable. A client already holding this exact
    // fallback may revalidate to a truthful 304.
    if (validatorMatches(fallbackEtag)) {
      return new Response(null, { status: 304, headers: headersFor('fallback') });
    }
    const headers = headersFor('fallback');
    if (typeof object.size === 'number') {
      headers['Content-Length'] = String(object.size);
    }
    return new Response(original, { status: 200, headers });
  }
  const headers = headersFor(expected);
  if (typeof object.size === 'number') {
    headers['Content-Length'] = String(object.size);
  }
  return new Response(object.body ?? null, { status: 200, headers });
}

/**
 * BE9 route classification for the abuse dashboard. The key is
 * attached only when this door's own allowlist accepted the path;
 * scan junk is counted as 'invalid' with no path recorded.
 */
export function classifyRoute(url) {
  if (url.pathname === '/health') return { routeClass: 'health', key: null };
  const parsed = validateKey(url.pathname);
  if (!parsed) return { routeClass: 'invalid', key: null };
  const routeClass = parsed.prefix === 'ext-index/'
    ? 'index'
    : parsed.prefix === 'release/'
      ? 'release'
      : 'asset';
  return { routeClass, key: parsed.key };
}

async function handle(request, env) {
  const url = new URL(request.url);
  // Count first, before method/health/R2: floods of cheap
  // refusals still cost Worker requests, so they drain the
  // same budget. No binding = nothing to count with; the
  // configured() gate below then refuses honestly (503),
  // while /health stays reachable to say why.
  if (hasRateLimiter(env)) {
    const limited = await checkRateLimit(request, env, url);
    if (limited) return limited;
  }
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return json({ error: 'method_not_allowed' }, 405, { Allow: 'GET, HEAD' });
  }
  // GET/HEAD with a body is never a legitimate asset fetch;
  // refuse instead of ignoring smuggled bytes.
  const contentLength = request.headers.get('Content-Length');
  if (
    request.headers.has('Transfer-Encoding') ||
    (contentLength !== null && contentLength.trim() !== '0')
  ) {
    return json({ error: 'bad_body' }, 400);
  }
  if (url.pathname === '/health') return health(env);
  if (!configured(env)) {
    // Bucket unbound or billing alert unproven: say so honestly
    // instead of serving from a billable bucket nobody watches.
    return json({ error: 'not_configured', configured: false }, 503);
  }
  return serveAsset(request, env, url);
}

export default {
  fetch: observe('hutatsu-assets', BUILD, handle, classifyRoute),
};
