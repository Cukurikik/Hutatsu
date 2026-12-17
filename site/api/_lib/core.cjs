'use strict';
/* Hutatsu V4 — proxy translator (Vercel Node function).
 * Kontrak: POST /api/v1/translate, GET /api/v1/languages, GET /api/v1/health.
 * Fail-closed: TRANSLATE_ENABLED harus "true" DAN env auth Supabase terpasang,
 * selain itu 503 jujur (proxy tidak pernah terbuka tanpa auth).
 * Log allowlist saja: tanpa teks, JWT, email, sub/IP mentah.
 */
const crypto = require('node:crypto');
const net = require('node:net');

const LANGUAGES = [
  ['auto', 'Auto-detect'], ['id', 'Indonesian'], ['en', 'English'],
  ['ja', 'Japanese'], ['ko', 'Korean'], ['zh-CN', 'Chinese (Simplified)'],
  ['zh-TW', 'Chinese (Traditional)'], ['ar', 'Arabic'], ['de', 'German'],
  ['es', 'Spanish'], ['fr', 'French'], ['hi', 'Hindi'], ['it', 'Italian'],
  ['ms', 'Malay'], ['nl', 'Dutch'], ['pl', 'Polish'], ['pt', 'Portuguese'],
  ['ru', 'Russian'], ['th', 'Thai'], ['tl', 'Filipino'], ['tr', 'Turkish'],
  ['uk', 'Ukrainian'], ['vi', 'Vietnamese'], ['fa', 'Persian'],
  ['ur', 'Urdu'], ['bn', 'Bengali'], ['ta', 'Tamil'], ['te', 'Telugu'],
  ['mr', 'Marathi'], ['sw', 'Swahili'], ['ha', 'Hausa'], ['yo', 'Yoruba'],
  ['ig', 'Igbo'], ['am', 'Amharic'], ['my', 'Burmese'], ['km', 'Khmer'],
  ['lo', 'Lao'], ['ne', 'Nepali'], ['si', 'Sinhala'], ['ps', 'Pashto'],
  ['ku', 'Kurdish'], ['az', 'Azerbaijani'], ['kk', 'Kazakh'],
  ['uz', 'Uzbek'], ['mn', 'Mongolian'], ['ka', 'Georgian'],
  ['hy', 'Armenian'], ['he', 'Hebrew'], ['el', 'Greek'], ['cs', 'Czech'],
  ['da', 'Danish'], ['fi', 'Finnish'], ['hu', 'Hungarian'],
  ['nb', 'Norwegian'], ['ro', 'Romanian'], ['sk', 'Slovak'],
  ['sr', 'Serbian'], ['sv', 'Swedish'], ['bg', 'Bulgarian'],
  ['hr', 'Croatian'], ['lt', 'Lithuanian'], ['lv', 'Latvian'],
  ['et', 'Estonian'], ['sl', 'Slovenian'], ['ca', 'Catalan'],
  ['eu', 'Basque'], ['gl', 'Galician'], ['is', 'Icelandic'],
  ['ga', 'Irish'], ['cy', 'Welsh'], ['mt', 'Maltese'], ['sq', 'Albanian'],
  ['mk', 'Macedonian'], ['bs', 'Bosnian'], ['be', 'Belarusian'],
  ['jv', 'Javanese'], ['su', 'Sundanese'],
];
const LANG_CODES = new Set(LANGUAGES.map(([c]) => c));
const PUBLIC_CONTENT_TYPES = new Set(['subtitle', 'synopsis', 'metadata']);
const CONTENT_TYPES = new Set([...PUBLIC_CONTENT_TYPES, 'user_text']);
const MAX_SEGMENTS = 100;
const MAX_CHARS = 20000;
const MAX_SEGMENT_CHARS = 1000;
const MAX_BODY_BYTES = 256 * 1024;
const TOTAL_BUDGET_MS = 12000;
const PROVIDER_VERSION = 'v1';
const PUBLIC_LINGVA_HOSTS = new Set([
  'lingva.ml', 'lingva.thedaviddelta.com', 'translate.plausibility.cloud',
  'lingva.garudalinux.org', 'translate.projectsegfau.lt',
  'lingva.lunar.icu', 'translate.igna.wtf', 'lingva.dialectapp.org',
]);

const MAX_CACHE_TTL_SECONDS = 30 * 24 * 3600;
const MAX_OUTPUT_SEGMENT_CHARS = 8000;
const MAX_UPSTREAM_JSON_BYTES = 512 * 1024;
const MEMORY_STORE_CAP = 5000;
const MEMORY_CACHE_BYTE_CAP = 4 * 1024 * 1024;
const MEMORY_STRICT_CAP = 5000;
const MEMORY_STRICT_BYTE_CAP = 8 * 1024 * 1024;
const JWKS_FORCE_COOLDOWN_MS = 60 * 1000;
const JWKS_FAILURE_COOLDOWN_MS = 60 * 1000;
const JWKS_CACHE_TTL_MS = 10 * 60 * 1000;
const JWKS_MAX_STALE_MS = 60 * 60 * 1000;
const NEGATIVE_KID_CAP = 256;
const MAX_IDEM_VALUE_BYTES = 1024 * 1024;

const sha256 = (s) => crypto.createHash('sha256').update(String(s)).digest('hex');
const hmacHex = (secret, s) => crypto.createHmac('sha256', secret)
  .update(String(s)).digest('hex');

/* M3: URL keluar wajib HTTPS + host publik. IP privat/link-local/loopback,
 * hostname lokal, dan userinfo ditolak; pengecualian hanya flag dev
 * eksplisit TRANSLATE_ALLOW_PRIVATE_UPSTREAM=true (http pun hanya ke host
 * privat/lokal saat flag itu). Hostname publik yang resolve ke IP privat
 * (DNS rebinding) tidak bisa dibuktikan di sini: mitigasi di checklist WAF/
 * egress README. Redirect selalu error di semua fetch keluar. */
function ipv4Parts(host) {
  const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
  if (!m) return null;
  const parts = m.slice(1).map(Number);
  return parts.some((x) => x > 255) ? 'invalid' : parts;
}
function isPrivateIpv4(host) {
  const parts = ipv4Parts(host);
  if (parts === null) return null;
  if (parts === 'invalid') return true;
  const [a, b, c] = parts;
  // Non-global: privat, loopback, link-local, CGNAT, benchmark,
  // TEST-NET-1/2/3 (tepat /24 dokumentasi, bukan seluruh /16),
  // multicast/reserved/broadcast.
  return a === 0 || a === 10 || a === 127 || a >= 224 ||
    (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) || (a === 192 && b === 0 && (c === 0 || c === 2)) ||
    (a === 192 && b === 88 && c === 99) ||
    (a === 198 && (b === 18 || b === 19)) ||
    (a === 198 && b === 51 && c === 100) ||
    (a === 203 && b === 0 && c === 113) ||
    (a === 100 && b >= 64 && b <= 127);
}
/* Parser IPv6 literal -> 8 grup 16-bit (termasuk IPv4 tertanam dan
 * bentuk ternormalisasi URL seperti ::ffff:7f00:1), null bila invalid. */
function parseIpv6(host) {
  let h = String(host || '').toLowerCase().replace(/^\[|\]$/g, '');
  const zone = h.indexOf('%');
  if (zone >= 0) h = h.slice(0, zone);
  if (!h.includes(':')) return null;
  const v4 = /(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})$/.exec(h);
  if (v4) {
    const parts = ipv4Parts(v4[1]);
    if (!parts || parts === 'invalid') return null;
    const hi = ((parts[0] << 8) | parts[1]).toString(16);
    const lo = ((parts[2] << 8) | parts[3]).toString(16);
    h = `${h.slice(0, v4.index)}${hi}:${lo}`;
  }
  const halves = h.split('::');
  if (halves.length > 2) return null;
  const parseSide = (side) => (side === '' ? []
    : side.split(':').map((g) => (/^[0-9a-f]{1,4}$/.test(g)
      ? Number.parseInt(g, 16) : NaN)));
  const left = parseSide(halves[0]);
  const right = halves.length === 2 ? parseSide(halves[1]) : [];
  if ([...left, ...right].some((g) => Number.isNaN(g))) return null;
  if (halves.length === 1) return left.length === 8 ? left : null;
  if (left.length + right.length > 7) return null;
  return [...left,
    ...Array(8 - left.length - right.length).fill(0), ...right];
}
function isPrivateIpv6(host) {
  const g = parseIpv6(host);
  if (!g) return true; // literal IPv6 invalid: tolak
  const [a, b, c] = g;
  const zeros = (n) => g.slice(0, n).every((x) => x === 0);
  if (zeros(8)) return true; // :: unspecified
  if (zeros(7) && g[7] === 1) return true; // ::1 loopback
  if (zeros(5) && g[5] === 0xffff) { // ::ffff:a.b.c.d mapped
    return isPrivateIpv4(
      `${g[6] >> 8}.${g[6] & 255}.${g[7] >> 8}.${g[7] & 255}`) !== false;
  }
  if (zeros(6)) return true; // ::/96 IPv4-compatible usang
  if ((a & 0xfe00) === 0xfc00) return true; // fc00::/7 ULA
  if ((a & 0xffc0) === 0xfe80) return true; // fe80::/10 link-local
  if ((a & 0xffc0) === 0xfec0) return true; // fec0::/10 site-local usang
  if ((a & 0xff00) === 0xff00) return true; // ff00::/8 multicast
  if (a === 0x0100 && b === 0 && c === 0 && g[3] === 0) return true; // 100::/64 discard
  if (a === 0x0064 && b === 0xff9b) return true; // 64:ff9b::/96 + 64:ff9b:1::/48 NAT64
  if (a === 0x2001 && b === 0x0db8) return true; // 2001:db8::/32 TEST-NET IPv6
  if (a === 0x3fff && (b & 0xf000) === 0) return true; // 3fff::/20 dokumentasi
  if (a === 0x2001 && b === 0x0000) return true; // 2001::/32 Teredo
  if (a === 0x2001 && b === 0x0002 && c === 0) return true; // 2001:2::/48 benchmark
  if (a === 0x2001 && (b & 0xfff0) === 0x0010) return true; // ORCHID usang
  if (a === 0x2001 && (b & 0xfff0) === 0x0020) return true; // ORCHIDv2
  if (a === 0x2002) { // 2002::/16 6to4: IPv4 tertanam menentukan
    return isPrivateIpv4(`${b >> 8}.${b & 255}.${c >> 8}.${c & 255}`) !== false;
  }
  return false; // IPv6 global publik lolos
}
function isPrivateHost(hostname) {
  const host = String(hostname || '').toLowerCase().replace(/\.$/, '');
  if (!host) return true;
  // Literal IP diperiksa sebelum syarat titik hostname: IPv6 publik
  // tidak memuat titik dan tidak boleh ikut tertolak karenanya.
  if (host.includes(':') || host.startsWith('[')) return isPrivateIpv6(host);
  const v4 = isPrivateIpv4(host);
  if (v4 !== null) return v4;
  if (host === 'localhost' || host.endsWith('.localhost') ||
      host.endsWith('.local') || host.endsWith('.internal') ||
      host.endsWith('.lan') || host.endsWith('.home') ||
      host.endsWith('.intranet') || !host.includes('.')) return true;
  return false;
}
function isSafeOutboundUrl(raw, allowPrivate) {
  let u;
  try { u = new URL(raw); } catch { return false; }
  if (u.username || u.password) return false;
  const priv = isPrivateHost(u.hostname);
  if (u.protocol === 'https:') return allowPrivate || !priv;
  if (u.protocol === 'http:') return Boolean(allowPrivate && priv);
  return false;
}
/* Baca JSON upstream dengan cap byte STREAMING: berhenti+cancel begitu
 * cap terlampaui, bukan menampung seluruh body dulu baru memeriksa.
 * Fallback text()/json() hanya untuk mock/implementasi tanpa body. */
async function readJsonCapped(res, maxBytes) {
  const cap = maxBytes || MAX_UPSTREAM_JSON_BYTES;
  const declared = res && res.headers &&
    typeof res.headers.get === 'function'
    ? Number(res.headers.get('content-length')) : NaN;
  const tooLarge = () => new Error('upstream_too_large');
  const body = res && res.body;
  if (Number.isFinite(declared) && declared > cap) {
    if (body && typeof body.cancel === 'function') {
      try { await body.cancel(); } catch { /* abaikan */ }
    }
    throw tooLarge();
  }
  if (body && (typeof body.getReader === 'function' ||
      typeof body[Symbol.asyncIterator] === 'function')) {
    const chunks = [];
    let size = 0;
    const push = (chunk) => {
      const buf = Buffer.isBuffer(chunk) ? chunk
        : Buffer.from(chunk instanceof Uint8Array ? chunk : String(chunk));
      size += buf.length;
      if (size > cap) throw tooLarge();
      chunks.push(buf);
    };
    if (typeof body.getReader === 'function') {
      const reader = body.getReader();
      try {
        for (;;) {
          const { done, value } = await reader.read();
          if (done) break;
          if (value) push(value);
        }
      } catch (e) {
        try { await reader.cancel(); } catch { /* abaikan */ }
        throw e;
      }
    } else {
      for await (const chunk of body) push(chunk);
    }
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  }
  if (res && typeof res.text === 'function') {
    const text = await res.text();
    if (Buffer.byteLength(text) > cap) throw tooLarge();
    return JSON.parse(text);
  }
  const data = await res.json();
  if (JSON.stringify(data).length > cap) throw tooLarge();
  return data;
}
const nowMs = () => Date.now();

function envInt(env, name, fallback, max) {
  const raw = env[name];
  if (raw === undefined || raw === '') return fallback;
  const n = Number.parseInt(raw, 10);
  // Nilai invalid/<=0 -> fallback jujur (bukan unlimited); nilai raksasa
  // di-cap agar salah ketik env tidak mematikan limit diam-diam.
  if (!Number.isFinite(n) || n <= 0) return fallback;
  return max ? Math.min(n, max) : n;
}
function isCleanAuthUrl(raw, allowPrivate) {
  if (!isSafeOutboundUrl(raw, allowPrivate)) return false;
  try {
    const u = new URL(raw);
    return !u.search && !u.hash; // iss/JWKS ber-query takkan pernah cocok
  } catch { return false; }
}

function readConfig(env) {
  const supabaseUrl = (env.SUPABASE_URL || '').replace(/\/+$/, '');
  const jwksUrl = env.SUPABASE_JWKS_URL ||
    (supabaseUrl ? `${supabaseUrl}/auth/v1/.well-known/jwks.json` : '');
  const issuer = env.SUPABASE_JWT_ISSUER ||
    (supabaseUrl ? `${supabaseUrl}/auth/v1` : '');
  const upstashUrl = (env.UPSTASH_REDIS_REST_URL || '').replace(/\/+$/, '');
  const upstashToken = env.UPSTASH_REDIS_REST_TOKEN || '';
  const allowPrivateUpstream =
    env.TRANSLATE_ALLOW_PRIVATE_UPSTREAM === 'true';
  const upstashWanted = Boolean(upstashUrl || upstashToken);
  const upstashValid = Boolean(upstashUrl && upstashToken &&
    isSafeOutboundUrl(upstashUrl, allowPrivateUpstream));
  const identitySecret = env.TRANSLATE_IDENTITY_HMAC_SECRET ||
    env.TRANSLATE_CACHE_HMAC_SECRET || '';
  return {
    enabled: env.TRANSLATE_ENABLED === 'true',
    allowAnonymous: env.TRANSLATE_ALLOW_ANONYMOUS === 'true',
    allowPrivateUpstream,
    supabaseUrl, jwksUrl, issuer,
    audience: (env.SUPABASE_JWT_AUDIENCE || 'authenticated').trim(),
    authConfigured: Boolean(jwksUrl && issuer &&
      (env.SUPABASE_JWT_AUDIENCE === undefined ||
        env.SUPABASE_JWT_AUDIENCE.trim()) &&
      isCleanAuthUrl(jwksUrl, allowPrivateUpstream) &&
      isCleanAuthUrl(issuer, allowPrivateUpstream)),
    upstash: upstashValid ? { url: upstashUrl, token: upstashToken } : null,
    // Env Upstash terpasang tapi tidak valid = konfigurasi rusak, bukan
    // degradasi diam-diam: operasi ketat (kuota/idempotency) fail-closed.
    upstashInvalid: upstashWanted && !upstashValid,
    identitySecret,
    authTimeoutMs: Math.min(Math.max(
      envInt(env, 'TRANSLATE_AUTH_TIMEOUT_MS', 4000), 100), 10000),
    storeTimeoutMs: Math.min(Math.max(
      envInt(env, 'TRANSLATE_STORE_TIMEOUT_MS', 3000), 100), 10000),
    cacheEnabled: env.TRANSLATE_CACHE_ENABLED !== 'false',
    cacheTtl: Math.min(envInt(env, 'TRANSLATE_CACHE_TTL_SECONDS',
      7 * 24 * 3600), MAX_CACHE_TTL_SECONDS),
    cacheHmacSecret: env.TRANSLATE_CACHE_HMAC_SECRET || '',
    upstreamTimeoutMs: Math.min(Math.max(
      envInt(env, 'TRANSLATE_UPSTREAM_TIMEOUT_MS', 7000), 100),
      TOTAL_BUDGET_MS),
    providerOrder: (env.TRANSLATE_PROVIDER_ORDER ||
      'google-translate-api-x,deep-translator,lingva')
      .split(',').map((s) => s.trim()).filter(Boolean),
    deepBaseUrl: (env.DEEP_TRANSLATOR_BASE_URL || '').replace(/\/+$/, ''),
    deepToken: env.DEEP_TRANSLATOR_SHARED_TOKEN || '',
    lingvaBaseUrl: (env.LINGVA_BASE_URL || '').replace(/\/+$/, ''),
    lingvaOwnerInstance: env.LINGVA_OWNER_INSTANCE === 'true',
    allowedOrigin: env.TRANSLATE_ALLOWED_ORIGIN || '',
    limits: {
      userPerMin: envInt(env, 'TRANSLATE_RATE_LIMIT_USER_PER_MIN', 60, 10000),
      userCharsDay: envInt(env, 'TRANSLATE_QUOTA_USER_CHARS_PER_DAY',
        200000, 100000000),
      guestPerMin: envInt(env, 'TRANSLATE_RATE_LIMIT_GUEST_PER_MIN', 10, 10000),
      guestCharsDay: envInt(env, 'TRANSLATE_QUOTA_GUEST_CHARS_PER_DAY',
        20000, 100000000),
      // Bucket IP pra-auth (invalid/auth-gagal ikut ter-limit sejauh bisa):
      // default 3x limit user agar request sah tidak tercekik bucket ini.
      preAuthPerMin: envInt(env, 'TRANSLATE_RATE_LIMIT_PREAUTH_PER_MIN',
        Math.max(envInt(env, 'TRANSLATE_RATE_LIMIT_USER_PER_MIN', 60, 10000),
          envInt(env, 'TRANSLATE_RATE_LIMIT_GUEST_PER_MIN', 10, 10000)) * 3,
        100000),
    },
  };
}

/* ---------- placeholder subtitle: jangan diterjemahkan ---------- */
const PLACEHOLDER_RE =
  /(\{\\[^}]*\}|<\/?[a-zA-Z][^>]*>|\{[a-zA-Z0-9_]+\}|%[sdif]|\\[Nnh])/g;
function protectPlaceholders(text) {
  const tokens = [];
  // Suffix acak yang dipastikan tidak ada di teks sumber: marker tidak bisa
  // bertabrakan dengan isi segmen maupun ditebak provider.
  let suffix = crypto.randomBytes(6).toString('hex');
  while (text.includes(`__HUTATSU_PH_${suffix}_`)) {
    suffix = crypto.randomBytes(6).toString('hex');
  }
  const protectedText = text.replace(PLACEHOLDER_RE, (m) => {
    tokens.push(m);
    return `__HUTATSU_PH_${suffix}_${tokens.length - 1}__`;
  });
  return { protectedText, tokens, suffix };
}
function restorePlaceholders(text, tokens, suffix) {
  let out = text;
  for (let i = 0; i < tokens.length; i++) {
    const marker = suffix
      ? `__HUTATSU_PH_${suffix}_${i}__` : `__HUTATSU_PH_${i}__`;
    // Tepat satu kemunculan: hilang/duplikat -> jujur gagal segmen ini.
    if (out.split(marker).length !== 2) return null;
    out = out.split(marker).join(tokens[i]);
  }
  return out;
}

/* ---------- validasi kontrak ---------- */
class ApiError extends Error {
  constructor(status, code, message, retryAfter) {
    super(message);
    this.status = status; this.code = code; this.retryAfter = retryAfter;
  }
}
function validateBody(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new ApiError(400, 'invalid_request', 'Body harus objek JSON.');
  }
  const source = body.source === undefined ? 'auto' : body.source;
  const target = body.target;
  const contentType = body.contentType === undefined
    ? 'subtitle' : body.contentType;
  if (typeof source !== 'string' || !LANG_CODES.has(source)) {
    throw new ApiError(400, 'invalid_request', 'source tidak dikenal.');
  }
  if (typeof target !== 'string' || target === 'auto' ||
      !LANG_CODES.has(target)) {
    throw new ApiError(400, 'invalid_request', 'target tidak dikenal.');
  }
  if (!CONTENT_TYPES.has(contentType)) {
    throw new ApiError(400, 'invalid_request', 'contentType tidak dikenal.');
  }
  if (!Array.isArray(body.segments) || body.segments.length === 0) {
    throw new ApiError(400, 'invalid_request', 'segments wajib 1-100 item.');
  }
  if (body.segments.length > MAX_SEGMENTS) {
    throw new ApiError(413, 'payload_too_large', 'Maksimal 100 segmen.');
  }
  const seen = new Set();
  let totalChars = 0;
  const segments = body.segments.map((s) => {
    if (!s || typeof s !== 'object' || typeof s.id !== 'string' ||
        s.id.length === 0 || s.id.length > 64 || typeof s.text !== 'string') {
      throw new ApiError(400, 'invalid_request', 'Segmen tidak valid.');
    }
    if (seen.has(s.id)) {
      throw new ApiError(400, 'invalid_request', 'id segmen duplikat.');
    }
    seen.add(s.id);
    if (s.text.length > MAX_SEGMENT_CHARS) {
      throw new ApiError(413, 'payload_too_large',
        'Segmen maksimal 1000 karakter.');
    }
    totalChars += s.text.length;
    return { id: s.id, text: s.text };
  });
  if (totalChars > MAX_CHARS) {
    throw new ApiError(413, 'payload_too_large',
      'Total maksimal 20000 karakter.');
  }
  return { source, target, contentType, segments, totalChars };
}

/* ---------- JWT Supabase via JWKS lokal ---------- */
function b64urlJson(part) {
  return JSON.parse(Buffer.from(part, 'base64url').toString('utf8'));
}
function createJwksVerifier(config, fetchImpl, opts = {}) {
  const forceCooldownMs = opts.forceCooldownMs || JWKS_FORCE_COOLDOWN_MS;
  const failureCooldownMs = opts.failureCooldownMs ||
    JWKS_FAILURE_COOLDOWN_MS;
  const cacheTtlMs = opts.cacheTtlMs || JWKS_CACHE_TTL_MS;
  const maxStaleMs = opts.maxStaleMs || JWKS_MAX_STALE_MS;
  let cache = { keys: null, fetchedAt: 0 };
  let inflight = null; // single-flight: satu fetch JWKS untuk semua verifier
  let lastForceAt = 0; // cooldown force-refresh kid-miss maks 1x/menit
  let lastFailureAt = 0; // cooldown sesudah fetch gagal: jangan hajar JWKS
  const negativeKids = new Map(); // kid tak dikenal -> expiry (cap+evict)
  function rememberNegative(kid) {
    negativeKids.delete(kid);
    negativeKids.set(kid, nowMs() + forceCooldownMs);
    while (negativeKids.size > NEGATIVE_KID_CAP) {
      negativeKids.delete(negativeKids.keys().next().value);
    }
  }
  const staleUsable = () => Boolean(cache.keys &&
    nowMs() - cache.fetchedAt <= maxStaleMs);
  /* Hasil: {keys, failed}. failed=true berarti keadaan kid TIDAK bisa
   * dibuktikan (fetch gagal / masih cooldown kegagalan): pemanggil wajib
   * 503 dan TIDAK boleh negative-cache kid. Cache stale (<= maxStale)
   * tetap dikembalikan agar kid yang dikenal bisa diverifikasi saat
   * JWKS down. */
  function fetchKeys(force) {
    const now = nowMs();
    if (!force && cache.keys && now - cache.fetchedAt < cacheTtlMs) {
      return Promise.resolve({ keys: cache.keys, failed: false });
    }
    if (inflight) return inflight;
    if (lastFailureAt && now - lastFailureAt < failureCooldownMs) {
      return Promise.resolve({
        keys: staleUsable() ? cache.keys : null, failed: true,
      });
    }
    if (force && now - lastForceAt < forceCooldownMs) {
      // Cooldown force sesudah fetch SUKSES terakhir (kegagalan sudah
      // ditangani di atas): cache yang ada otoritatif untuk negative.
      return Promise.resolve({ keys: cache.keys, failed: false });
    }
    if (force) lastForceAt = now;
    inflight = (async () => {
      try {
        const res = await fetchImpl(config.jwksUrl, {
          signal: AbortSignal.timeout(
            Math.min(3000, config.authTimeoutMs || 3000)),
          redirect: 'error',
          headers: { accept: 'application/json' },
        });
        if (!res.ok) throw new Error('jwks_unavailable');
        const data = await readJsonCapped(res, 256 * 1024);
        if (!data || !Array.isArray(data.keys)) {
          throw new Error('jwks_invalid');
        }
        cache = {
          keys: data.keys.filter((k) => k && typeof k.kid === 'string' &&
            k.kid.length <= 128 &&
            (k.kty === undefined || k.kty === 'RSA' || k.kty === 'EC') &&
            (k.use === undefined || k.use === 'sig')).slice(0, 32),
          fetchedAt: nowMs(),
        };
        lastFailureAt = 0;
        return { keys: cache.keys, failed: false };
      } catch {
        lastFailureAt = nowMs();
        return { keys: staleUsable() ? cache.keys : null, failed: true };
      }
    })().finally(() => { inflight = null; });
    return inflight;
  }
  const authUnavailable = () => new ApiError(503, 'auth_unavailable',
    'Verifikasi token tidak tersedia, coba lagi nanti.',
    Math.max(1, Math.ceil(failureCooldownMs / 1000)));
  return async function verify(token) {
    const parts = String(token || '').split('.');
    if (parts.length !== 3) throw new ApiError(401, 'unauthorized', 'Token tidak valid.');
    let header; let payload;
    try { header = b64urlJson(parts[0]); payload = b64urlJson(parts[1]); }
    catch { throw new ApiError(401, 'unauthorized', 'Token tidak valid.'); }
    if (!['RS256', 'ES256'].includes(header.alg) || !header.kid) {
      throw new ApiError(401, 'unauthorized', 'Token tidak valid.');
    }
    if (typeof header.kid !== 'string' || header.kid.length > 128) {
      throw new ApiError(401, 'unauthorized', 'Token tidak valid.');
    }
    const negExpiry = negativeKids.get(header.kid);
    if (negExpiry && negExpiry > nowMs()) {
      throw new ApiError(401, 'unauthorized', 'Token tidak valid.');
    }
    let result = await fetchKeys(false);
    let jwk = result.keys && result.keys.find((k) => k.kid === header.kid);
    if (!jwk) {
      if (result.failed) throw authUnavailable(); // tanpa negative-cache
      result = await fetchKeys(true);
      jwk = result.keys && result.keys.find((k) => k.kid === header.kid);
      if (!jwk && result.failed) throw authUnavailable();
    }
    if (!jwk) {
      // Hanya fetch sukses yang membuktikan kid tidak dikenal.
      rememberNegative(header.kid);
      throw new ApiError(401, 'unauthorized', 'Token tidak valid.');
    }
    let ok = false;
    try {
      const key = crypto.createPublicKey({ key: jwk, format: 'jwk' });
      const signed = Buffer.from(`${parts[0]}.${parts[1]}`);
      const sig = Buffer.from(parts[2], 'base64url');
      ok = header.alg === 'RS256'
        ? crypto.verify('RSA-SHA256', signed, key, sig)
        : crypto.verify('SHA256', signed,
            { key, dsaEncoding: 'ieee-p1363' }, sig);
    } catch { ok = false; }
    const nowSec = Math.floor(nowMs() / 1000);
    const audOk = payload.aud === config.audience ||
      (Array.isArray(payload.aud) && payload.aud.includes(config.audience));
    if (!ok || payload.iss !== config.issuer || !audOk ||
        typeof payload.sub !== 'string' || !payload.sub ||
        typeof payload.exp !== 'number' || payload.exp <= nowSec ||
        (typeof payload.nbf === 'number' && payload.nbf > nowSec + 60)) {
      throw new ApiError(401, 'unauthorized', 'Token tidak valid.');
    }
    return {
      sub: payload.sub,
      anonymous: payload.is_anonymous === true || payload.role === 'anon',
    };
  };
}

/* ---------- store: Upstash bila env ada, degradasi memori jujur ----------
 * M4+re-review: Map cache terpisah dari Map ketat kuota/idempotency,
 * keduanya cap entri+byte; cache tak bisa mengevict kuota/idem dan
 * Map ketat penuh fail-closed. Error
 * pipeline Upstash diperiksa per perintah. Operasi ketat (kuota,
 * idempotency) fail-closed 503 bila Upstash terkonfigurasi tapi error/
 * tidak valid — tidak jatuh ke memori per-instance yang bisa dilewati.
 * Cache konten tetap degradasi tanpa-cache. INCRBY+EXPIRE dan
 * complete/release idempotency atomik via Lua EVAL. */
const LUA_INCR = "local v=redis.call('INCRBY',KEYS[1],ARGV[1]) " +
  "if redis.call('TTL',KEYS[1])<0 then " +
  "redis.call('EXPIRE',KEYS[1],ARGV[2]) end return v";
/* Pengembalian kuota: hanya kurangi kunci yang masih ada, jangan pernah
 * menciptakan nilai negatif sesudah kunci kedaluwarsa. */
const LUA_DECR = "if redis.call('EXISTS',KEYS[1])==1 then " +
  "return redis.call('INCRBY',KEYS[1],ARGV[1]) end return 0";
const LUA_IDEM_SWAP = "local cur=redis.call('GET',KEYS[1]) if cur then " +
  "local ok,d=pcall(cjson.decode,cur) " +
  "if ok and d.token==ARGV[1] then " +
  "if ARGV[2]=='' then redis.call('DEL',KEYS[1]) " +
  "else redis.call('SET',KEYS[1],ARGV[2],'EX',ARGV[3]) end " +
  "return 1 end end return 0";

function createStore(config, fetchImpl, opts = {}) {
  /* MEDIUM-2: Map cache konten TERPISAH dari Map ketat (kuota +
   * idempotency). Banjir entri cache hanya mengevict cache sendiri,
   * tidak pernah bisa menghapus kuota/idempotency. Keduanya di-cap
   * jumlah entri DAN total byte. Map ketat tidak mengevict entri hidup:
   * penuh -> fail-closed 503 (kedaluwarsa dibersihkan dulu). */
  const strictUnavailable = () => new ApiError(503, 'store_unavailable',
    'Penyimpanan kuota tidak tersedia, coba lagi nanti.', 30);
  function makeMemory(entryCap, byteCap, strict) {
    const map = new Map(); // key -> {value, expiresAt, bytes}
    let totalBytes = 0;
    const entryBytes = (k, v) =>
      Buffer.byteLength(String(k)) + Buffer.byteLength(String(v)) + 64;
    const drop = (k) => {
      const e = map.get(k);
      if (e) { totalBytes -= e.bytes; map.delete(k); }
    };
    const pruneExpired = () => {
      const now = nowMs();
      for (const [k, e] of map) if (e.expiresAt <= now) drop(k);
    };
    return {
      map,
      get bytes() { return totalBytes; },
      get(k) {
        const e = map.get(k);
        if (!e) return null;
        if (e.expiresAt <= nowMs()) { drop(k); return null; }
        return e.value;
      },
      peekExpiry(k) {
        const e = map.get(k);
        return e && e.expiresAt > nowMs() ? e.expiresAt : null;
      },
      delete: drop,
      /* ttlSeconds null = pertahankan expiry lama (kuota). Return false
       * hanya untuk cache yang dilewati; ketat penuh -> lempar 503
       * tanpa mengubah entri lama. */
      set(k, value, ttlSeconds) {
        const bytes = entryBytes(k, value);
        if (bytes > byteCap) {
          if (strict) throw strictUnavailable();
          return false;
        }
        const old = map.get(k);
        const oldBytes = old && old.expiresAt > nowMs() ? old.bytes : 0;
        if (old && old.expiresAt <= nowMs()) drop(k);
        const projected = () => totalBytes - oldBytes + bytes;
        const projectedSize = () => map.size + (oldBytes ? 0 : 1);
        if (projected() > byteCap || projectedSize() > entryCap) {
          pruneExpired();
        }
        if (strict) {
          if (projected() > byteCap || projectedSize() > entryCap) {
            throw strictUnavailable();
          }
        } else {
          while (projected() > byteCap || projectedSize() > entryCap) {
            const oldest = map.keys().next().value;
            if (oldest === undefined) break;
            if (oldest === k) { // target tertua: pindah ke belakang dulu
              const e = map.get(k); map.delete(k); map.set(k, e);
              if (map.size === 1) break;
              continue;
            }
            drop(oldest);
          }
        }
        const expiresAt = ttlSeconds === null
          ? (old && old.expiresAt > nowMs() ? old.expiresAt
            : nowMs() + 60 * 1000)
          : nowMs() + ttlSeconds * 1000;
        drop(k);
        map.set(k, { value, expiresAt, bytes });
        totalBytes += bytes;
        return true;
      },
    };
  }
  const cacheMemory = makeMemory(opts.memoryCap || MEMORY_STORE_CAP,
    opts.cacheByteCap || MEMORY_CACHE_BYTE_CAP, false);
  const strictMemory = makeMemory(opts.strictMemoryCap || MEMORY_STRICT_CAP,
    opts.strictByteCap || MEMORY_STRICT_BYTE_CAP, true);
  async function pipeline(commands) {
    const res = await fetchImpl(`${config.upstash.url}/pipeline`, {
      method: 'POST',
      redirect: 'error',
      signal: AbortSignal.timeout(config.storeTimeoutMs || 3000),
      headers: {
        authorization: `Bearer ${config.upstash.token}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify(commands),
    });
    if (!res.ok) throw new Error('upstash_unavailable');
    const data = await readJsonCapped(res, 4 * 1024 * 1024);
    if (!Array.isArray(data) || data.length !== commands.length) {
      throw new Error('upstash_invalid_response');
    }
    return data.map((r) => {
      if (!r || typeof r !== 'object' || r.error) {
        throw new Error('upstash_command_error');
      }
      return 'result' in r ? r.result : null;
    });
  }
  return {
    mode: config.upstash ? 'upstash'
      : (config.upstashInvalid ? 'invalid' : 'memory'),
    /* Layak produksi hanya Upstash + secret HMAC stabil: memori
     * per-instance tidak menjamin kuota/idempotency antar-instance. */
    productionReady: Boolean(config.upstash && config.identitySecret),
    _memory: cacheMemory.map, // untuk test cap/evict cache
    _cacheMemory: cacheMemory.map,
    _strictMemory: strictMemory.map,
    _memoryBytes: () => cacheMemory.bytes,
    _strictMemoryBytes: () => strictMemory.bytes,
    async mget(keys) {
      if (!keys.length) return [];
      if (config.upstash) {
        try {
          const [r] = await pipeline([['MGET', ...keys]]);
          return Array.isArray(r) ? r : keys.map(() => null);
        } catch { return keys.map(() => null); } // degradasi tanpa-cache
      }
      if (config.upstashInvalid) return keys.map(() => null);
      return keys.map((k) => cacheMemory.get(k));
    },
    async setMany(entries, ttlSeconds) {
      if (!entries.length) return;
      if (config.upstash) {
        try {
          await pipeline(entries.map(([k, v]) => ['SET', k, v, 'EX', ttlSeconds]));
          return;
        } catch { return; } // cache gagal simpan bukan error pengguna
      }
      if (config.upstashInvalid) return;
      for (const [k, v] of entries) cacheMemory.set(k, v, ttlSeconds);
    },
    async get(key) { return (await this.mget([key]))[0]; },
    async set(key, value, ttlSeconds) {
      return this.setMany([[key, value]], ttlSeconds);
    },
    /* Baca ketat (idempotency): error store = 503, bukan anggap kosong. */
    async getStrict(key) {
      if (config.upstash) {
        try {
          const [r] = await pipeline([['GET', key]]);
          return r === undefined ? null : r;
        } catch { throw strictUnavailable(); }
      }
      if (config.upstashInvalid) throw strictUnavailable();
      return strictMemory.get(key);
    },
    /* Reservasi idempotency atomik: true bila kita pemiliknya. */
    async reserve(key, value, ttlSeconds) {
      if (config.upstash) {
        try {
          const [r] = await pipeline(
            [['SET', key, value, 'NX', 'EX', ttlSeconds]]);
          return r === 'OK';
        } catch { throw strictUnavailable(); }
      }
      if (config.upstashInvalid) throw strictUnavailable();
      if (strictMemory.get(key) !== null) return false; // atomik 1 thread
      strictMemory.set(key, value, ttlSeconds); // penuh -> 503, bukan evict
      return true;
    },
    /* Ganti/hapus reservasi hanya bila token cocok (pemilik sama). */
    async swapReservation(key, token, value, ttlSeconds) {
      if (config.upstash) {
        try {
          const [r] = await pipeline([['EVAL', LUA_IDEM_SWAP, 1, key,
            token, value || '', ttlSeconds || 600]]);
          return Number(r) === 1;
        } catch { throw strictUnavailable(); }
      }
      if (config.upstashInvalid) throw strictUnavailable();
      const cur = strictMemory.get(key);
      let parsed = null;
      try { parsed = cur && JSON.parse(cur); } catch { parsed = null; }
      if (!parsed || parsed.token !== token) return false;
      if (value) strictMemory.set(key, value, ttlSeconds || 600);
      else strictMemory.delete(key);
      return true;
    },
    /* Kuota atomik: INCRBY + EXPIRE hanya bila belum ada TTL (Lua).
     * by negatif = pengembalian kuota, hanya pada kunci yang masih ada.
     * Upstash error -> fail-closed 503. */
    async incrBy(key, by, ttlSeconds) {
      if (config.upstash) {
        try {
          const script = by < 0 ? LUA_DECR : LUA_INCR;
          const [value] = await pipeline(
            [['EVAL', script, 1, key, by, ttlSeconds]]);
          const n = Number(value);
          if (!Number.isFinite(n)) throw new Error('upstash_invalid_value');
          return n;
        } catch { throw strictUnavailable(); }
      }
      if (config.upstashInvalid) throw strictUnavailable();
      const existing = strictMemory.get(key);
      if (by < 0 && existing === null) return 0; // jangan buat negatif
      const cur = Number(existing || 0) + by;
      strictMemory.set(key, String(cur),
        existing === null ? ttlSeconds : null);
      return cur;
    },
  };
}

/* ---------- circuit breaker per provider ---------- */
function createBreakers() {
  const state = new Map();
  const get = (name) => state.get(name) ||
    { failures: 0, openUntil: 0, lastOkAt: null };
  return {
    isOpen(name) { return get(name).openUntil > nowMs(); },
    recordOk(name) {
      if (!state.has(name) && state.size >= 64) {
        state.delete(state.keys().next().value);
      }
      state.set(name, { failures: 0, openUntil: 0, lastOkAt: new Date().toISOString() });
    },
    recordFailure(name, status) {
      if (!state.has(name) && state.size >= 64) {
        state.delete(state.keys().next().value);
      }
      const s = get(name);
      s.failures += 1;
      if (status === 429 || status === 403 || s.failures >= 3) {
        s.openUntil = nowMs() + 5 * 60 * 1000;
      }
      state.set(name, s);
    },
    snapshot(names) {
      return names.map((name) => {
        const s = get(name);
        return {
          name,
          breaker: s.openUntil > nowMs() ? 'open'
            : (s.failures > 0 ? 'half-open' : 'closed'),
          lastOkAt: s.lastOkAt,
        };
      });
    },
  };
}

/* ---------- adapter provider ---------- */
function withTimeout(promise, ms) {
  return Promise.race([
    promise,
    new Promise((_, reject) => setTimeout(
      () => reject(Object.assign(new Error('upstream_timeout'), { code: 'timeout' })), ms)),
  ]);
}
function upstreamStatus(err) {
  const m = /(\b429\b|\b403\b|\b5\d\d\b)/.exec(String(err && err.message || ''));
  return m ? Number(m[1]) : (err && err.status) || null;
}

function createProviders(config, deps) {
  const fetchImpl = deps.fetchImpl;
  return {
    'google-translate-api-x': {
      // Jujur terbatas: require.resolve hanya membuktikan paket
      // terpasang+ter-resolve dari lokasi file ini (atau di-inject
      // test), BUKAN require() sukses, API cocok, atau upstream hidup.
      // package.json saja tidak cukup; kesehatan lihat breaker/lastOkAt.
      configured: Boolean(deps.googleTranslate) || (() => {
        try { require.resolve('google-translate-api-x'); return true; }
        catch { return false; }
      })(),
      async translate(texts, source, target, timeoutMs) {
        const translate = deps.googleTranslate ||
          require('google-translate-api-x');
        const fn = typeof translate === 'function'
          ? translate : translate.translate || translate.default;
        const opts = { to: target, forceBatch: true };
        if (source !== 'auto') opts.from = source;
        const result = await withTimeout(
          Promise.resolve(fn(texts, opts)), timeoutMs);
        const arr = Array.isArray(result) ? result : [result];
        return texts.map((_, i) => {
          const r = arr[i];
          const t = typeof r === 'string' ? r : r && r.text;
          return typeof t === 'string' && t.length <= MAX_OUTPUT_SEGMENT_CHARS
            ? t : undefined;
        });
      },
    },
    'deep-translator': {
      /* Layanan Python terpisah (provider non-Google). Tanpa env URL/token
         adapter ini stub jujur: tidak dikonfigurasi, dilewati. */
      configured: Boolean(config.deepBaseUrl && config.deepToken &&
        isSafeOutboundUrl(config.deepBaseUrl, config.allowPrivateUpstream)),
      async translate(texts, source, target, timeoutMs) {
        const res = await fetchImpl(`${config.deepBaseUrl}/translate`, {
          method: 'POST',
          redirect: 'error',
          signal: AbortSignal.timeout(timeoutMs),
          headers: {
            'content-type': 'application/json',
            authorization: `Bearer ${config.deepToken}`,
          },
          body: JSON.stringify({ source, target, texts }),
        });
        if (!res.ok) {
          throw Object.assign(new Error(`deep_upstream_${res.status}`),
            { status: res.status });
        }
        const data = await readJsonCapped(res);
        const arr = Array.isArray(data.texts) ? data.texts
          : (data.segments || []).map((s) => s && s.text);
        return texts.map((_, i) => (typeof arr[i] === 'string' &&
          arr[i].length <= MAX_OUTPUT_SEGMENT_CHARS ? arr[i] : undefined));
      },
    },
    lingva: {
      /* Hanya instance owner sendiri: wajib flag eksplisit + HTTPS +
         host bukan instance publik yang dikenal. Default mati. */
      configured: Boolean(config.lingvaBaseUrl && config.lingvaOwnerInstance &&
        isOwnerLingva(config.lingvaBaseUrl, config.allowPrivateUpstream)),
      async translate(texts, source, target, timeoutMs) {
        const out = [];
        const deadline = nowMs() + timeoutMs;
        for (const text of texts) {
          const remaining = deadline - nowMs();
          if (remaining <= 0) { out.push(undefined); continue; }
          const url = `${config.lingvaBaseUrl}/api/v1/${source}/${target}/` +
            encodeURIComponent(text);
          const res = await fetchImpl(url, {
            redirect: 'error',
            signal: AbortSignal.timeout(remaining),
            headers: { accept: 'application/json' },
          });
          if (!res.ok) {
            throw Object.assign(new Error(`lingva_upstream_${res.status}`),
              { status: res.status });
          }
          const data = await readJsonCapped(res, 64 * 1024);
          out.push(data && typeof data.translation === 'string' &&
            data.translation.length <= MAX_OUTPUT_SEGMENT_CHARS
            ? data.translation : undefined);
        }
        return out;
      },
    },
  };
}
function isOwnerLingva(baseUrl, allowPrivate) {
  try {
    const u = new URL(baseUrl);
    return isSafeOutboundUrl(baseUrl, allowPrivate) &&
      u.protocol === 'https:' && !PUBLIC_LINGVA_HOSTS.has(u.hostname);
  } catch { return false; }
}

/* ---------- handler utama (DI untuk test) ---------- */
function createService(env, deps = {}) {
  const config = readConfig(env || {});
  const fetchImpl = deps.fetchImpl || globalThis.fetch;
  const store = deps.store || createStore(config, fetchImpl);
  const breakers = deps.breakers || createBreakers();
  const verifyJwt = deps.verifyJwt || createJwksVerifier(config, fetchImpl);
  const providers = deps.providers || createProviders(config, { ...deps, fetchImpl });
  const log = deps.log || ((line) => console.log(JSON.stringify(line)));

  const cacheUsable = config.cacheEnabled && Boolean(config.cacheHmacSecret);
  const cacheKey = (source, target, text) => 'tr:v1:' + crypto
    .createHmac('sha256', config.cacheHmacSecret)
    .update(`${source}|${target}|${PROVIDER_VERSION}|${text.trim()}`)
    .digest('hex');
  // Hash identitas selalu HMAC. Secret stabil wajib bila Upstash dipakai
  // (kunci kuota harus sama antar-instance); tanpa Upstash secret efemer
  // per-proses cukup dan tidak bisa di-brute dari hash bocor.
  const identitySecret = config.identitySecret ||
    crypto.randomBytes(32).toString('hex');
  const identityHash = (v) => hmacHex(identitySecret, v);
  const shortIdentity = (v) => (v ? identityHash(v).slice(0, 12) : null);

  function limitsFor(identity) {
    return identity.anonymous
      ? { perMin: config.limits.guestPerMin, charsDay: config.limits.guestCharsDay }
      : { perMin: config.limits.userPerMin, charsDay: config.limits.userCharsDay };
  }
  function assertStrictStoreReady() {
    if (config.upstash && !config.identitySecret) {
      throw new ApiError(503, 'store_not_configured',
        'Secret HMAC identitas wajib bersama Upstash.', 30);
    }
  }
  /* Charge limit atomik per kunci dengan rollback: bila kunci kedua
   * melewati cap / store error, increment kunci sebelumnya (dan yang
   * gagal) dikembalikan agar percobaan ditolak tidak ikut membakar
   * kuota. refund(n) mengembalikan sebagian/seluruh charge yang sama
   * (kunci hari/menit yang sama, bukan kunci periode berikutnya). */
  async function chargeLimit(checks, amount, ttlSeconds, retryAfter) {
    const applied = [];
    let remaining = amount;
    const refund = async (n) => {
      const give = n === undefined ? remaining : Math.min(n, remaining);
      if (give <= 0) return;
      remaining -= give;
      for (const key of applied) {
        await store.incrBy(key, -give, ttlSeconds).catch(() => {});
      }
    };
    try {
      for (const [key, cap] of checks) {
        const value = await store.incrBy(key, amount, ttlSeconds);
        applied.push(key);
        if (value !== null && value > cap) {
          await refund();
          throw new ApiError(429, 'rate_limited',
            'Kuota terjemahan tercapai, coba lagi nanti.', retryAfter);
        }
      }
    } catch (e) {
      if (!(e instanceof ApiError) || e.status !== 429) await refund();
      throw e;
    }
    return { refund };
  }
  /* Limit IP pra-auth: request invalid/auth-gagal ikut ter-limit
   * sejauh bisa (sebelum verifikasi JWT menyentuh JWKS), bucket
   * terpisah agar request sah tidak terhitung dua kali di bucket IP
   * utama. Store ketat error -> fail-closed 503 seperti kuota lain. */
  async function checkPreAuthLimit(ip) {
    assertStrictStoreReady();
    const minute = Math.floor(nowMs() / 60000);
    const ipHash = identityHash(ip || 'unknown');
    await chargeLimit(
      [[`rl:req:preauth:ip:${ipHash}:${minute}`,
        config.limits.preAuthPerMin]], 1, 60, 60);
  }
  /* M2: limit REQUEST selalu kena, termasuk replay idempotency. */
  async function checkRequestLimit(identity, ip) {
    assertStrictStoreReady();
    const lim = limitsFor(identity);
    const minute = Math.floor(nowMs() / 60000);
    const who = identityHash(identity.sub);
    const ipHash = identityHash(ip || 'unknown');
    await chargeLimit([
      [`rl:req:${who}:${minute}`, lim.perMin],
      [`rl:req:ip:${ipHash}:${minute}`, lim.perMin * 3],
    ], 1, 60, 60);
  }
  /* Kuota karakter hanya segmen yang benar-benar dikirim upstream:
   * cache-hit, segmen kosong, dan replay tidak kena. Segmen yang
   * berakhir untranslated dikembalikan lewat charge.refund(). */
  async function checkCharQuota(identity, ip, totalChars) {
    if (!totalChars) return null;
    const lim = limitsFor(identity);
    const day = new Date().toISOString().slice(0, 10);
    const who = identityHash(identity.sub);
    const ipHash = identityHash(ip || 'unknown');
    return chargeLimit([
      [`rl:chars:${who}:${day}`, lim.charsDay],
      [`rl:chars:ip:${ipHash}:${day}`, lim.charsDay * 3],
    ], totalChars, 86400, secondsToUtcMidnight());
  }
  function secondsToUtcMidnight() {
    const d = new Date();
    const end = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate() + 1);
    return Math.max(1, Math.ceil((end - d.getTime()) / 1000));
  }

  async function translate(input, identity, ip, idempotencyKey) {
    const started = nowMs();
    const requestId = crypto.randomUUID();
    const finish = (payload, provider, fallbackUsed, cacheHitRatio, status) => {
      log({
        requestId, route: 'translate', status: status || 200,
        provider: provider || null, fallbackUsed: Boolean(fallbackUsed),
        segmentCount: input.segments.length,
        charBucket: input.totalChars < 1000 ? '<1k'
          : input.totalChars <= 5000 ? '1k-5k' : '5k-20k',
        cacheHitRatio, latencyMs: nowMs() - started,
        subHash: shortIdentity(identity.sub), ipHash: shortIdentity(ip),
        anonymous: identity.anonymous,
      });
      return payload;
    };

    await checkRequestLimit(identity, ip);

    /* M2 idempotency: reservasi atomik sebelum kerja. Replay hasil selesai
     * tanpa upstream & tanpa kuota karakter, tapi limit request di atas
     * tetap kena. Request bersamaan kunci sama -> 409 in-progress.
     * Sejauh store: Upstash SET NX + Lua swap; memori atomik 1 thread
     * (antar-instance tanpa Upstash tidak terjamin, jujur di README). */
    let idem = null;
    if (idempotencyKey) {
      const bodyHash = sha256(JSON.stringify(input));
      const key = `idem:${identityHash(identity.sub)}:` +
        hmacHex(identitySecret, idempotencyKey);
      const token = crypto.randomUUID();
      const reserved = await store.reserve(key, JSON.stringify(
        { state: 'pending', bodyHash, token }), 120);
      if (!reserved) {
        const prior = await store.getStrict(key);
        if (prior && Buffer.byteLength(String(prior)) >
            MAX_IDEM_VALUE_BYTES) {
          throw new ApiError(409, 'idempotency_in_progress',
            'Request dengan Idempotency-Key ini sedang diproses.', 2);
        }
        let parsed = null;
        try { parsed = prior && JSON.parse(prior); } catch { parsed = null; }
        if (parsed && parsed.bodyHash !== bodyHash) {
          throw new ApiError(409, 'idempotency_conflict',
            'Idempotency-Key dipakai untuk body berbeda.');
        }
        if (parsed && parsed.state === 'done' && parsed.payload) {
          return finish(parsed.payload, parsed.payload.provider,
            false, parsed.payload.cached ? 1 : 0, 200);
        }
        if (parsed && parsed.state === 'pending') {
          throw new ApiError(409, 'idempotency_in_progress',
            'Request dengan Idempotency-Key ini sedang diproses.', 2);
        }
        // Entri lama format {bodyHash,payload} atau rusak/kedaluwarsa di
        // tengah: format lama di-replay, sisanya 409 jujur (coba lagi).
        if (parsed && parsed.payload) {
          return finish(parsed.payload, parsed.payload.provider,
            false, parsed.payload.cached ? 1 : 0, 200);
        }
        throw new ApiError(409, 'idempotency_in_progress',
          'Request dengan Idempotency-Key ini sedang diproses.', 2);
      }
      idem = { key, token, bodyHash };
    }
    const releaseIdem = async () => {
      if (idem) await store.swapReservation(idem.key, idem.token, null)
        .catch(() => {});
    };

    const results = new Map(); // id -> {status, text, provider}
    const pending = [];
    for (const seg of input.segments) {
      if (!seg.text.trim()) {
        results.set(seg.id,
          { status: 'untranslated', text: null, provider: null });
      } else pending.push(seg);
    }

    /* Cache hanya contentType publik + HMAC secret terpasang. */
    const useCache = cacheUsable && PUBLIC_CONTENT_TYPES.has(input.contentType);
    let cacheHits = 0;
    let toTranslate = pending;
    if (useCache && pending.length) {
      const keys = pending.map((s) => cacheKey(input.source, input.target, s.text));
      const values = await store.mget(keys).catch(() => keys.map(() => null));
      toTranslate = [];
      pending.forEach((seg, i) => {
        const v = values[i];
        if (typeof v === 'string' && v &&
            v.length <= MAX_OUTPUT_SEGMENT_CHARS) {
          results.set(seg.id, { status: 'cached', text: v, provider: null });
          cacheHits += 1;
        } else toTranslate.push(seg);
      });
    }

    /* Kuota karakter sesudah cache: hanya segmen miss yang kena. */
    const chargeChars = toTranslate.reduce((n, seg) => n + seg.text.length, 0);
    let quotaCharge = null;
    try {
      quotaCharge = await checkCharQuota(identity, ip, chargeChars);
    } catch (e) {
      await releaseIdem();
      throw e;
    }
    try {
      const providersUsed = [];
      let fallbackUsed = false;
      const deadline = started + TOTAL_BUDGET_MS;
      let remaining = toTranslate;
      const order = config.providerOrder.filter((n) => providers[n]);
      for (let i = 0; i < order.length && remaining.length; i++) {
        const name = order[i];
        const provider = providers[name];
        if (!provider.configured || breakers.isOpen(name)) continue;
        const budget = Math.min(config.upstreamTimeoutMs, deadline - nowMs());
        if (budget <= 0) break;
        const prepared = remaining.map((s) => protectPlaceholders(s.text));
        try {
          const texts = await provider.translate(
            prepared.map((pp) => pp.protectedText),
            input.source, input.target, budget);
          const still = [];
          let anyOk = false;
          remaining.forEach((seg, idx) => {
            const raw = texts && texts[idx];
            const restored = typeof raw === 'string' && raw &&
                raw.length <= MAX_OUTPUT_SEGMENT_CHARS
              ? restorePlaceholders(raw, prepared[idx].tokens,
                  prepared[idx].suffix) : null;
            if (restored && restored.length <= MAX_OUTPUT_SEGMENT_CHARS) {
              results.set(seg.id,
                { status: 'translated', text: restored, provider: name });
              anyOk = true;
            } else still.push(seg);
          });
          if (anyOk) {
            if (!providersUsed.includes(name)) providersUsed.push(name);
            fallbackUsed = fallbackUsed || i > 0 || order.slice(0, i)
              .some((n) => providers[n] && providers[n].configured);
            breakers.recordOk(name);
            if (useCache) {
              const entries = remaining
                .filter((seg) => results.get(seg.id) &&
                  results.get(seg.id).status === 'translated' &&
                  results.get(seg.id).provider === name)
                .map((seg) => [cacheKey(input.source, input.target, seg.text),
                  results.get(seg.id).text]);
              await store.setMany(entries, config.cacheTtl).catch(() => {});
            }
          } else {
            breakers.recordFailure(name, null);
          }
          remaining = still;
        } catch (err) {
          breakers.recordFailure(name, upstreamStatus(err));
          /* lanjut fallback; segmen tetap pending, bukan teks sumber */
        }
      }
      for (const seg of remaining) {
        results.set(seg.id,
          { status: 'untranslated', text: null, provider: null });
      }
      if (quotaCharge && remaining.length) {
        // Gagal diterjemahkan = kuota karakter segmen itu dikembalikan.
        const refundChars = remaining.reduce(
          (n, seg) => n + seg.text.length, 0);
        await quotaCharge.refund(refundChars).catch(() => {});
      }

      const segments = input.segments.map((seg) => ({
        id: seg.id, ...results.get(seg.id),
      }));
      const providerUsed = providersUsed.length === 0 ? null
        : providersUsed.length === 1 ? providersUsed[0] : 'mixed';
      const payload = {
        requestId,
        source: input.source,
        target: input.target,
        provider: providerUsed,
        cached: segments.length > 0 &&
          segments.every((seg) => seg.status === 'cached'),
        segments,
      };
      if (idem) {
        const anyOk = segments.some((seg) => seg.status !== 'untranslated');
        if (anyOk || pending.length === 0) {
          // Gagal complete: reservasi pending kedaluwarsa sendiri (120 dtk),
          // payload tetap dikembalikan; duplikat tertahan selama itu.
          await store.swapReservation(idem.key, idem.token, JSON.stringify(
            { state: 'done', bodyHash: idem.bodyHash, token: idem.token,
              payload }), 600).catch(() => {});
        } else {
          await releaseIdem(); // semua upstream gagal: boleh retry kunci sama
        }
      }
      const ratio = input.segments.length
        ? cacheHits / input.segments.length : 0;
      return finish(payload, providerUsed, fallbackUsed, ratio, 200);
    } catch (e) {
      if (quotaCharge) await quotaCharge.refund().catch(() => {});
      await releaseIdem();
      throw e;
    }
  }

  function logError(requestId, err) {
    log({ requestId, route: 'translate', status: err.status || 500,
      errorCode: err.code || 'internal_error' });
  }
  return { config, store, breakers, verifyJwt, providers, translate,
    checkPreAuthLimit, logError };
}

/* ---------- lapisan HTTP (req/res gaya Vercel Node) ---------- */
function sendJson(res, status, payload, extraHeaders) {
  res.statusCode = status;
  res.setHeader('content-type', 'application/json; charset=utf-8');
  res.setHeader('cache-control', 'no-store');
  res.setHeader('x-content-type-options', 'nosniff');
  for (const [k, v] of Object.entries(extraHeaders || {})) res.setHeader(k, v);
  res.end(JSON.stringify(payload));
}
function sendError(res, requestId, err) {
  const headers = {};
  if (err.retryAfter) headers['retry-after'] = String(err.retryAfter);
  sendJson(res, err.status || 500, {
    error: { code: err.code || 'internal_error',
      message: err.status ? err.message : 'Kesalahan internal.' },
    requestId,
  }, headers);
}
async function readBody(req) {
  const declared = req.headers &&
    Number(req.headers['content-length']);
  if (Number.isFinite(declared) && declared > MAX_BODY_BYTES) {
    throw new ApiError(413, 'payload_too_large', 'Body terlalu besar.');
  }
  if (req.body !== undefined && req.body !== null) {
    if (typeof req.body === 'object') {
      // Body sudah di-parse Vercel: tetap cap ukuran serialisasinya.
      let size = 0;
      try { size = Buffer.byteLength(JSON.stringify(req.body)); }
      catch { throw new ApiError(400, 'invalid_request', 'JSON tidak valid.'); }
      if (size > MAX_BODY_BYTES) {
        throw new ApiError(413, 'payload_too_large', 'Body terlalu besar.');
      }
      return req.body;
    }
    if (typeof req.body === 'string') {
      if (Buffer.byteLength(req.body) > MAX_BODY_BYTES) {
        throw new ApiError(413, 'payload_too_large', 'Body terlalu besar.');
      }
      try { return JSON.parse(req.body); }
      catch { throw new ApiError(400, 'invalid_request', 'JSON tidak valid.'); }
    }
    throw new ApiError(400, 'invalid_request', 'JSON tidak valid.');
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    const buf = Buffer.isBuffer(chunk) ? chunk : Buffer.from(String(chunk));
    size += buf.length;
    if (size > MAX_BODY_BYTES) {
      throw new ApiError(413, 'payload_too_large', 'Body terlalu besar.');
    }
    chunks.push(buf);
  }
  if (!size) throw new ApiError(400, 'invalid_request', 'JSON tidak valid.');
  try { return JSON.parse(Buffer.concat(chunks).toString('utf8')); }
  catch { throw new ApiError(400, 'invalid_request', 'JSON tidak valid.'); }
}
function assertJsonContentType(req) {
  const raw = req.headers && req.headers['content-type'];
  const value = Array.isArray(raw) ? raw[0] : raw;
  const media = typeof value === 'string'
    ? value.split(';')[0].trim().toLowerCase() : '';
  if (media !== 'application/json' && !media.endsWith('+json')) {
    throw new ApiError(415, 'unsupported_media_type',
      'Content-Type harus application/json.');
  }
}
/* IP klien di belakang Vercel: x-real-ip / x-vercel-forwarded-for
 * dipasang platform dan tidak bisa di-spoof klien seperti entri pertama
 * x-forwarded-for. Nilai header wajib IP valid; selain itu jatuh ke
 * socket, lalu 'unknown' (satu bucket bersama, bukan bypass). */
function clientIp(req) {
  const headers = (req && req.headers) || {};
  const first = (v) => (Array.isArray(v) ? v[0] : v);
  const candidates = [
    first(headers['x-real-ip']),
    typeof first(headers['x-vercel-forwarded-for']) === 'string'
      ? first(headers['x-vercel-forwarded-for']).split(',')[0] : null,
    typeof first(headers['x-forwarded-for']) === 'string'
      ? first(headers['x-forwarded-for']).split(',')[0] : null,
    req && req.socket && req.socket.remoteAddress,
  ];
  for (const candidate of candidates) {
    if (typeof candidate !== 'string') continue;
    let ip = candidate.trim().replace(/^\[|\]$/g, '');
    if (ip.startsWith('::ffff:') && net.isIP(ip.slice(7)) === 4) {
      ip = ip.slice(7);
    }
    const zone = ip.indexOf('%');
    if (zone >= 0) ip = ip.slice(0, zone);
    if (net.isIP(ip)) return ip;
  }
  return 'unknown';
}
function applyCors(req, res, config) {
  const origin = req.headers && req.headers.origin;
  if (config.allowedOrigin && origin === config.allowedOrigin) {
    res.setHeader('access-control-allow-origin', origin);
    res.setHeader('vary', 'Origin');
    res.setHeader('access-control-allow-headers',
      'authorization, content-type, idempotency-key');
    res.setHeader('access-control-allow-methods', 'POST, GET, OPTIONS');
    return true;
  }
  return false;
}

let defaultService = null;
function getService() {
  if (!defaultService) defaultService = createService(process.env);
  return defaultService;
}

async function handleTranslate(req, res, service) {
  const svc = service || getService();
  const requestId = crypto.randomUUID();
  try {
    applyCors(req, res, svc.config);
    if (req.method === 'OPTIONS') { res.statusCode = 204; return res.end(); }
    if (req.method !== 'POST') {
      throw new ApiError(405, 'method_not_allowed', 'Gunakan POST.');
    }
    if (!svc.config.enabled) {
      throw new ApiError(503, 'disabled', 'Proxy translator dimatikan.');
    }
    if (!svc.config.authConfigured) {
      throw new ApiError(503, 'auth_not_configured',
        'Autentikasi belum dikonfigurasi.');
    }
    const ip = clientIp(req);
    if (svc.checkPreAuthLimit) await svc.checkPreAuthLimit(ip);
    const auth = (req.headers && req.headers.authorization) || '';
    const token = /^Bearer\s+(.+)$/i.exec(auth);
    if (!token) throw new ApiError(401, 'unauthorized', 'Token wajib ada.');
    let identity;
    try {
      identity = await withTimeout(
        Promise.resolve(svc.verifyJwt(token[1].trim())),
        svc.config.authTimeoutMs || 4000);
    } catch (e) {
      if (e instanceof ApiError) throw e;
      throw new ApiError(503, 'auth_unavailable',
        'Verifikasi token melewati batas waktu.', 5);
    }
    if (identity.anonymous && !svc.config.allowAnonymous) {
      throw new ApiError(403, 'forbidden', 'Tamu tidak diizinkan.');
    }
    const idem = req.headers && req.headers['idempotency-key'];
    if (idem !== undefined && (typeof idem !== 'string' ||
        !idem.trim() || idem.length > 128 ||
        /[\u0000-\u001f\u007f]/.test(idem))) {
      throw new ApiError(400, 'invalid_request', 'Idempotency-Key tidak valid.');
    }
    assertJsonContentType(req);
    const input = validateBody(await readBody(req));
    const payload = await svc.translate(input, identity, ip, idem);
    sendJson(res, 200, payload);
  } catch (err) {
    if (!(err instanceof ApiError)) {
      err = new ApiError(500, 'internal_error', 'Kesalahan internal.');
    }
    if (svc.logError) svc.logError(requestId, err);
    sendError(res, requestId, err);
  }
}

function handleLanguages(req, res) {
  if (req.method !== 'GET') {
    return sendError(res, crypto.randomUUID(),
      new ApiError(405, 'method_not_allowed', 'Gunakan GET.'));
  }
  res.statusCode = 200;
  res.setHeader('content-type', 'application/json; charset=utf-8');
  res.setHeader('cache-control',
    'public, s-maxage=86400, stale-while-revalidate=604800');
  res.setHeader('x-content-type-options', 'nosniff');
  res.end(JSON.stringify({
    languages: LANGUAGES.map(([code, name]) => ({ code, name })),
  }));
}

function handleHealth(req, res, service) {
  const svc = service || getService();
  if (req.method !== 'GET') {
    return sendError(res, crypto.randomUUID(),
      new ApiError(405, 'method_not_allowed', 'Gunakan GET.'));
  }
  const names = Object.keys(svc.providers);
  const order = [...new Set((svc.config.providerOrder || [])
    .filter((n) => svc.providers[n]))];
  const snapshot = svc.breakers.snapshot(names);
  const breakerOf = (n) => {
    const p = snapshot.find((x) => x.name === n);
    return p ? p.breaker : 'closed';
  };
  /* ok hanya bila provider DALAM order terkonfigurasi+breaker tidak
   * terbuka semua DAN store layak produksi (Upstash+secret stabil).
   * Memori = degraded jujur ok:false, bukan sehat palsu. */
  const orderConfigured = order.filter(
    (n) => svc.providers[n].configured);
  const orderUsable = orderConfigured.filter(
    (n) => breakerOf(n) !== 'open');
  const storeProductionReady = svc.store.productionReady !== undefined
    ? Boolean(svc.store.productionReady)
    : Boolean(svc.store.mode === 'upstash' && svc.config.identitySecret);
  const reasons = [];
  if (!svc.config.enabled) reasons.push('disabled');
  if (!svc.config.authConfigured) reasons.push('auth_not_configured');
  if (!orderConfigured.length) reasons.push('no_provider_in_order');
  else if (!orderUsable.length) reasons.push('provider_breaker_open');
  if (svc.store.mode === 'invalid') reasons.push('store_invalid');
  else if (!storeProductionReady) {
    reasons.push(svc.store.mode === 'memory'
      ? 'store_memory_degraded' : 'store_not_production_ready');
  }
  const ok = reasons.length === 0;
  sendJson(res, ok ? 200 : 503, {
    ok,
    degraded: !ok,
    degradedReasons: reasons,
    productionReady: ok,
    enabled: svc.config.enabled,
    authConfigured: svc.config.authConfigured,
    allowAnonymous: svc.config.allowAnonymous,
    store: svc.store.mode,
    storeProductionReady,
    identityHash: svc.config.identitySecret ? 'hmac' : 'hmac-ephemeral',
    cache: svc.config.cacheEnabled && svc.config.cacheHmacSecret
      ? 'hmac' : 'off',
    providerOrder: order,
    providers: snapshot.map((p) => ({
      ...p,
      configured: Boolean(svc.providers[p.name].configured),
      inOrder: order.includes(p.name),
    })),
  }); // sendJson: cache-control no-store, health tidak di-cache CDN
}

module.exports = {
  LANGUAGES, LANG_CODES, MAX_SEGMENTS, MAX_CHARS, ApiError,
  readConfig, validateBody, protectPlaceholders, restorePlaceholders,
  createJwksVerifier, createStore, createBreakers, createProviders,
  createService, handleTranslate, handleLanguages, handleHealth,
  isOwnerLingva, isSafeOutboundUrl, isPrivateHost, clientIp,
  readJsonCapped, MAX_CACHE_TTL_SECONDS, MAX_OUTPUT_SEGMENT_CHARS,
  JWKS_FAILURE_COOLDOWN_MS,
};
