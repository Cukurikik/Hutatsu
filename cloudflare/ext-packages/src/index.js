// Hutatsu Ekstensi Terkelola R2.1+R2.2 — Worker API index + paket R2.
// Read-only publik: hanya GET/HEAD, tanpa listing, tanpa tulis.
// Bucket R2 privat (binding internal), KV hanya cache index.
// API key/account ID Cloudflare tidak pernah ada di sini/aplikasi.

const CHANNELS = new Set(["official", "community"]);
const SITE_RE = /^[a-z0-9][a-z0-9-]{0,63}$/;
const VERSION_RE = /^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$/;
const FILE_RE = /^[a-z0-9][a-z0-9._-]*\.apk$/;
const INDEX_MAX_BYTES = 2 * 1024 * 1024;

function configured(env) {
  return Boolean(env.EXT_PACKAGES && env.EXT_INDEX_KV &&
    env.BILLING_ALERT_CONFIRMED === "true");
}
function ttl(env) {
  const n = Number(env.INDEX_CACHE_TTL_SECONDS || 300);
  if (!Number.isFinite(n)) return 300;
  return Math.min(3600, Math.max(60, Math.floor(n)));
}
function baseHeaders(type, cache) {
  return {
    "content-type": type,
    "cache-control": cache,
    "x-content-type-options": "nosniff",
  };
}
function notFound() { return new Response("not found", { status: 404, headers: baseHeaders("text/plain", "no-store") }); }
function unavailable() {
  return Response.json({ configured: false }, { status: 503, headers: { "cache-control": "no-store" } });
}

// Returns {kind:"index"|"package", channel, key} or null (404).
export function parseRoute(pathname) {
  if (typeof pathname !== "string" || pathname.includes("%") ||
      pathname.includes("\\") || pathname.includes("//")) return null;
  const seg = pathname.split("/").slice(1);
  if (seg.some((s) => s === "" || s === "." || s === "..")) return null;
  if (seg.length === 3 && seg[0] === "ext-index" && CHANNELS.has(seg[1]) &&
      seg[2] === "index.json") {
    return { kind: "index", channel: seg[1], key: `ext-index/${seg[1]}/index.json` };
  }
  if (seg.length === 5 && seg[0] === "ext-packages" && CHANNELS.has(seg[1]) &&
      SITE_RE.test(seg[2]) && VERSION_RE.test(seg[3]) && FILE_RE.test(seg[4]) &&
      !seg[4].includes("..")) {
    return { kind: "package", channel: seg[1], key: seg.join("/") };
  }
  return null;
}


// R2.2: hanya envelope index bertanda tangan yang disajikan.
// Verifikasi Ed25519 penuh di aplikasi (pin kunci publik); Worker
// menolak bentuk tak bertanda tangan agar KV/R2 beracun tidak
// menyajikan index lama/asing.
export function signedIndexShapeOk(body, channel) {
  let o; try { o = JSON.parse(body); } catch { return false; }
  if (!o || typeof o !== "object" || Array.isArray(o)) return false;
  if (o.schemaVersion !== 2 || o.channel !== channel) return false;
  if (typeof o.generatedAt !== "string" || !Array.isArray(o.entries)) return false;
  const sig = o.signature;
  if (!sig || sig.alg !== "Ed25519" || typeof sig.keyId !== "string" ||
      typeof sig.value !== "string" || typeof sig.publicKey !== "string") return false;
  try {
    return atob(sig.value).length === 64 && atob(sig.publicKey).length === 32;
  } catch { return false; }
}

function etagMatches(req, etag) {
  const inm = req.headers.get("if-none-match");
  return Boolean(inm && etag && inm.split(",").map((s) => s.trim()).includes(etag));
}

async function serveIndex(req, env, route) {
  const cacheKey = `index:${route.channel}`;
  const cached = await env.EXT_INDEX_KV.get(cacheKey);
  if (cached) {
    let parsed = null;
    try { parsed = JSON.parse(cached); } catch { parsed = null; }
    const bodyOk = Boolean(parsed && typeof parsed.body === "string" &&
      parsed.body.length <= INDEX_MAX_BYTES &&
      signedIndexShapeOk(parsed.body, route.channel));
    if (parsed && bodyOk && typeof parsed.etag === "string") {
      const h = baseHeaders("application/json", `public, max-age=${ttl(env)}, must-revalidate`);
      h.etag = parsed.etag; h["x-index-cache"] = "hit";
      if (etagMatches(req, parsed.etag)) return new Response(null, { status: 304, headers: h });
      return new Response(req.method === "HEAD" ? null : parsed.body, { headers: h });
    }
  }
  const obj = await env.EXT_PACKAGES.get(route.key);
  if (!obj) return notFound();
  if (obj.size > INDEX_MAX_BYTES) return new Response("index too large", { status: 502, headers: baseHeaders("text/plain", "no-store") });
  const body = await obj.text();
  if (!signedIndexShapeOk(body, route.channel)) {
    return new Response("index unsigned", { status: 502, headers: baseHeaders("text/plain", "no-store") });
  }
  const etag = obj.httpEtag || `"${obj.etag}"`;
  if (req.method === "GET") {
    await env.EXT_INDEX_KV.put(cacheKey, JSON.stringify({ body, etag }),
      { expirationTtl: ttl(env) });
  }
  const h = baseHeaders("application/json", `public, max-age=${ttl(env)}, must-revalidate`);
  h.etag = etag; h["x-index-cache"] = "miss";
  if (etagMatches(req, etag)) return new Response(null, { status: 304, headers: h });
  return new Response(req.method === "HEAD" ? null : body, { headers: h });
}

async function servePackage(req, env, route) {
  const range = req.headers.get("range");
  let opts;
  let start = 0, end = null;
  if (range) {
    const m = /^bytes=([0-9]+)-([0-9]*)$/.exec(range.trim());
    if (!m) return new Response("bad range", { status: 416, headers: baseHeaders("text/plain", "no-store") });
    start = Number(m[1]); end = m[2] === "" ? null : Number(m[2]);
    if (end !== null && end < start) return new Response("bad range", { status: 416, headers: baseHeaders("text/plain", "no-store") });
    opts = { range: end === null ? { offset: start } : { offset: start, length: end - start + 1 } };
  }
  const obj = await env.EXT_PACKAGES.get(route.key, opts);
  if (!obj) return notFound();
  const etag = obj.httpEtag || `"${obj.etag}"`;
  const h = baseHeaders("application/vnd.android.package-archive",
    "public, max-age=31536000, immutable");
  h.etag = etag; h["accept-ranges"] = "bytes";
  if (!range && etagMatches(req, etag)) return new Response(null, { status: 304, headers: h });
  if (range) {
    const total = obj.size;
    if (start >= total) {
      h["content-range"] = `bytes */${total}`;
      return new Response(null, { status: 416, headers: h });
    }
    const last = Math.min(end === null ? total - 1 : end, total - 1);
    h["content-range"] = `bytes ${start}-${last}/${total}`;
    h["content-length"] = String(last - start + 1);
    return new Response(req.method === "HEAD" ? null : obj.body, { status: 206, headers: h });
  }
  h["content-length"] = String(obj.size);
  return new Response(req.method === "HEAD" ? null : obj.body, { headers: h });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname === "/health" && (req.method === "GET" || req.method === "HEAD")) {
      if (!configured(env)) return unavailable();
      return Response.json({ configured: true, build: "r2-2" },
        { headers: { "cache-control": "no-store" } });
    }
    if (req.method !== "GET" && req.method !== "HEAD") {
      return new Response("method not allowed", { status: 405, headers: { allow: "GET, HEAD" } });
    }
    if (!configured(env)) return unavailable();
    if (url.search) return notFound();
    const route = parseRoute(url.pathname);
    if (!route) return notFound();
    return route.kind === "index" ? serveIndex(req, env, route)
      : servePackage(req, env, route);
  },
};
