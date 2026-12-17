'use strict';
/* Hutatsu V4 — proxy translator (Vercel Node function).
 * Kontrak: POST /api/v1/translate, GET /api/v1/languages, GET /api/v1/health.
 * Fail-closed: TRANSLATE_ENABLED harus "true" DAN env auth Supabase terpasang,
 * selain itu 503 jujur (proxy tidak pernah terbuka tanpa auth).
 * Log allowlist saja: tanpa teks, JWT, email, sub/IP mentah.
 */
const crypto = require('node:crypto');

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
const JWKS_FORCE_COOLDOWN_MS = 60 * 1000;
const NEGATIVE_KID_CAP = 256;

const sha256 = (s) => crypto.createHash('sha256').update(String(s)).digest('hex');
const hmacHex = (secret, s) => crypto.createHmac('sha256', secret)
  .update(String(s)).digest('hex');

/* M3: URL keluar wajib HTTPS + host publik. IP privat/link-local/loopback,
 * hostname lokal, dan userinfo ditolak; pengecualian hanya flag dev
 * eksplisit TRANSLATE_ALLOW_PRIVATE_UPSTREAM=true (http pun hanya ke host
 * privat/lokal saat flag itu). Hostname publik yang resolve ke IP privat
 * (DNS rebinding) tidak bisa dibuktikan di sini: mitigasi di checklist WAF/
 * egress README. Redirect selalu error di semua fetch keluar. */
function isPrivateIpv4(host) {
  const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
  if (!m) return null;
  const [a, b] = [Number(m[1]), Number(m[2])];
  if ([a, b, Number(m[3]), Number(m[4])].some((x) => x > 255)) return true;
  return a === 0 || a === 10 || a === 127 || a >= 224 ||
    (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) || (a === 192 && Number(m[3]) === 0) ||
    (a === 198 && (b === 18 || b === 19)) ||
    (a === 100 && b >= 64 && b <= 127) || (a === 198 && b === 51) ||
    (a === 203 && b === 0);
}
function isPrivateHost(hostname) {
  const host = String(hostname || '').toLowerCase().replace(/\.$/, '');
  if (!host) return true;
  if (host === 'localhost' || host.endsWith('.localhost') ||
      host.endsWith('.local') || host.endsWith('.internal') ||
      host.endsWith('.lan') || host.endsWith('.home') ||
      host.endsWith('.intranet') || !host.includes('.')) return true;
  const v4 = isPrivateIpv4(host);
  if (v4 !== null) return v4;
  if (host.includes(':')) { // IPv6 literal (URL.hostname tanpa kurung)
    const h = host.replace(/^\[|\]$/g, '');
    if (h === '::' || h === '::1') return true;
    if (/^fe[89abcf]/.test(h) || /^f[cd]/.test(h) || /^ff/.test(h)) return true;
    const mapped = /::ffff:(\d+\.\d+\.\d+\.\d+)$/.exec(h);
    if (mapped) return isPrivateIpv4(mapped[1]) !== false;
    return false;
  }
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
async function readJsonCapped(res, maxBytes) {
  const cap = maxBytes || MAX_UPSTREAM_JSON_BYTES;
  if (res && typeof res.text === 'function') {
    const text = await res.text();
    if (Buffer.byteLength(text) > cap) throw new Error('upstream_too_large');
    return JSON.parse(text);
  }
  const data = await res.json();
  if (JSON.stringify(data).length > cap) throw new Error('upstream_too_large');
  return data;
}
const nowMs = () => Date.now();

function envInt(env, name, fallback) {
  const n = Number.parseInt(env[name], 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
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
    audience: env.SUPABASE_JWT_AUDIENCE || 'authenticated',
    authConfigured: Boolean(jwksUrl && issuer &&
      isSafeOutboundUrl(jwksUrl, allowPrivateUpstream) &&
      isSafeOutboundUrl(issuer, allowPrivateUpstream)),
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
    upstreamTimeoutMs: Math.min(
      envInt(env, 'TRANSLATE_UPSTREAM_TIMEOUT_MS', 7000), TOTAL_BUDGET_MS),
    providerOrder: (env.TRANSLATE_PROVIDER_ORDER ||
      'google-translate-api-x,deep-translator,lingva')
      .split(',').map((s) => s.trim()).filter(Boolean),
    deepBaseUrl: (env.DEEP_TRANSLATOR_BASE_URL || '').replace(/\/+$/, ''),
    deepToken: env.DEEP_TRANSLATOR_SHARED_TOKEN || '',
    lingvaBaseUrl: (env.LINGVA_BASE_URL || '').replace(/\/+$/, ''),
    lingvaOwnerInstance: env.LINGVA_OWNER_INSTANCE === 'true',
    allowedOrigin: env.TRANSLATE_ALLOWED_ORIGIN || '',
    limits: {
      userPerMin: envInt(env, 'TRANSLATE_RATE_LIMIT_USER_PER_MIN', 60),
      userCharsDay: envInt(env, 'TRANSLATE_QUOTA_USER_CHARS_PER_DAY', 200000),
      guestPerMin: envInt(env, 'TRANSLATE_RATE_LIMIT_GUEST_PER_MIN', 10),
      guestCharsDay: envInt(env, 'TRANSLATE_QUOTA_GUEST_CHARS_PER_DAY', 20000),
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
function createJwksVerifier(config, fetchImpl) {
  let cache = { keys: null, fetchedAt: 0 };
  let inflight = null; // single-flight: satu fetch JWKS untuk semua verifier
  let lastForceAt = 0; // cooldown force-refresh kid-miss maks 1x/menit
  const negativeKids = new Map(); // kid tak dikenal -> expiry (cap+evict)
  function rememberNegative(kid) {
    negativeKids.delete(kid);
    negativeKids.set(kid, nowMs() + JWKS_FORCE_COOLDOWN_MS);
    while (negativeKids.size > NEGATIVE_KID_CAP) {
      negativeKids.delete(negativeKids.keys().next().value);
    }
  }
  function fetchKeys(force) {
    if (!force && cache.keys && nowMs() - cache.fetchedAt < 10 * 60 * 1000) {
      return Promise.resolve(cache.keys);
    }
    if (force && nowMs() - lastForceAt < JWKS_FORCE_COOLDOWN_MS) {
      return Promise.resolve(cache.keys); // cooldown: pakai cache apa adanya
    }
    if (inflight) return inflight;
    if (force) lastForceAt = nowMs();
    inflight = (async () => {
      const res = await fetchImpl(config.jwksUrl, {
        signal: AbortSignal.timeout(3000),
        redirect: 'error',
        headers: { accept: 'application/json' },
      });
      if (!res.ok) throw new Error('jwks_unavailable');
      const data = await readJsonCapped(res, 256 * 1024);
      if (!data || !Array.isArray(data.keys)) throw new Error('jwks_invalid');
      cache = {
        keys: data.keys.filter((k) => k && typeof k.kid === 'string' &&
          k.kid.length <= 128).slice(0, 32),
        fetchedAt: nowMs(),
      };
      return cache.keys;
    })().finally(() => { inflight = null; });
    return inflight;
  }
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
    let keys = await fetchKeys(false).catch(() => null);
    let jwk = keys && keys.find((k) => k.kid === header.kid);
    if (!jwk) {
      keys = await fetchKeys(true).catch(() => null);
      jwk = keys && keys.find((k) => k.kid === header.kid);
    }
    if (!jwk) {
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
 * M4: Map memori di-cap + evict (kedaluwarsa dulu, lalu tertua). Error
 * pipeline Upstash diperiksa per perintah. Operasi ketat (kuota,
 * idempotency) fail-closed 503 bila Upstash terkonfigurasi tapi error/
 * tidak valid — tidak jatuh ke memori per-instance yang bisa dilewati.
 * Cache konten tetap degradasi tanpa-cache. INCRBY+EXPIRE dan
 * complete/release idempotency atomik via Lua EVAL. */
const LUA_INCR = "local v=redis.call('INCRBY',KEYS[1],ARGV[1]) " +
  "if redis.call('TTL',KEYS[1])<0 then " +
  "redis.call('EXPIRE',KEYS[1],ARGV[2]) end return v";
const LUA_IDEM_SWAP = "local cur=redis.call('GET',KEYS[1]) if cur then " +
  "local ok,d=pcall(cjson.decode,cur) " +
  "if ok and d.token==ARGV[1] then " +
  "if ARGV[2]=='' then redis.call('DEL',KEYS[1]) " +
  "else redis.call('SET',KEYS[1],ARGV[2],'EX',ARGV[3]) end " +
  "return 1 end end return 0";

function createStore(config, fetchImpl, opts = {}) {
  const cap = opts.memoryCap || MEMORY_STORE_CAP;
  const memory = new Map(); // key -> {value, expiresAt}
  const memGet = (k) => {
    const e = memory.get(k);
    if (!e) return null;
    if (e.expiresAt <= nowMs()) { memory.delete(k); return null; }
    return e.value;
  };
  const memSet = (k, value, ttlSeconds) => {
    memory.delete(k);
    memory.set(k, { value, expiresAt: nowMs() + ttlSeconds * 1000 });
    if (memory.size > cap) {
      const now = nowMs();
      for (const [key, e] of memory) {
        if (memory.size <= cap) break;
        if (e.expiresAt <= now) memory.delete(key);
      }
      while (memory.size > cap) memory.delete(memory.keys().next().value);
    }
  };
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
  const strictUnavailable = () => new ApiError(503, 'store_unavailable',
    'Penyimpanan kuota tidak tersedia, coba lagi nanti.', 30);
  return {
    mode: config.upstash ? 'upstash'
      : (config.upstashInvalid ? 'invalid' : 'memory'),
    _memory: memory, // untuk test cap/evict
    async mget(keys) {
      if (!keys.length) return [];
      if (config.upstash) {
        try {
          const [r] = await pipeline([['MGET', ...keys]]);
          return Array.isArray(r) ? r : keys.map(() => null);
        } catch { return keys.map(() => null); } // degradasi tanpa-cache
      }
      if (config.upstashInvalid) return keys.map(() => null);
      return keys.map(memGet);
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
      for (const [k, v] of entries) memSet(k, v, ttlSeconds);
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
      return memGet(key);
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
      if (memGet(key) !== null) return false; // tanpa await: atomik 1 thread
      memSet(key, value, ttlSeconds);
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
      const cur = memGet(key);
      let parsed = null;
      try { parsed = cur && JSON.parse(cur); } catch { parsed = null; }
      if (!parsed || parsed.token !== token) return false;
      if (value) memSet(key, value, ttlSeconds || 600);
      else memory.delete(key);
      return true;
    },
    /* Kuota atomik: INCRBY + EXPIRE hanya bila belum ada TTL (Lua).
     * Upstash error -> fail-closed 503. */
    async incrBy(key, by, ttlSeconds) {
      if (config.upstash) {
        try {
          const [value] = await pipeline(
            [['EVAL', LUA_INCR, 1, key, by, ttlSeconds]]);
          const n = Number(value);
          if (!Number.isFinite(n)) throw new Error('upstash_invalid_value');
          return n;
        } catch { throw strictUnavailable(); }
      }
      if (config.upstashInvalid) throw strictUnavailable();
      const existing = memory.get(key);
      const cur = Number(memGet(key) || 0) + by;
      const keepExpiry = existing && existing.expiresAt > nowMs()
        ? existing.expiresAt : nowMs() + ttlSeconds * 1000;
      memory.delete(key);
      memory.set(key, { value: String(cur), expiresAt: keepExpiry });
      if (memory.size > cap) {
        while (memory.size > cap) memory.delete(memory.keys().next().value);
      }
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
      // Jujur: hanya terkonfigurasi bila paket benar-benar bisa di-require
      // (atau di-inject test). package.json saja tidak cukup.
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
  /* M2: limit REQUEST selalu kena, termasuk replay idempotency. */
  async function checkRequestLimit(identity, ip) {
    assertStrictStoreReady();
    const lim = limitsFor(identity);
    const minute = Math.floor(nowMs() / 60000);
    const who = identityHash(identity.sub);
    const ipHash = identityHash(ip || 'unknown');
    const checks = [
      [`rl:req:${who}:${minute}`, lim.perMin],
      [`rl:req:ip:${ipHash}:${minute}`, lim.perMin * 3],
    ];
    for (const [key, cap] of checks) {
      const value = await store.incrBy(key, 1, 60);
      if (value !== null && value > cap) {
        throw new ApiError(429, 'rate_limited',
          'Kuota terjemahan tercapai, coba lagi nanti.', 60);
      }
    }
  }
  /* Kuota karakter hanya untuk kerja baru (bukan replay). */
  async function checkCharQuota(identity, ip, totalChars) {
    const lim = limitsFor(identity);
    const day = new Date().toISOString().slice(0, 10);
    const who = identityHash(identity.sub);
    const ipHash = identityHash(ip || 'unknown');
    const checks = [
      [`rl:chars:${who}:${day}`, lim.charsDay],
      [`rl:chars:ip:${ipHash}:${day}`, lim.charsDay * 3],
    ];
    for (const [key, cap] of checks) {
      const value = await store.incrBy(key, totalChars, 86400);
      if (value !== null && value > cap) {
        throw new ApiError(429, 'rate_limited',
          'Kuota terjemahan tercapai, coba lagi nanti.',
          secondsToUtcMidnight());
      }
    }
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

    try {
      await checkCharQuota(identity, ip, input.totalChars);
    } catch (e) {
      await releaseIdem();
      throw e;
    }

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
  }

  function logError(requestId, err) {
    log({ requestId, route: 'translate', status: err.status || 500,
      errorCode: err.code || 'internal_error' });
  }
  return { config, store, breakers, verifyJwt, providers, translate, logError };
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
  if (req.body !== undefined && req.body !== null) {
    if (typeof req.body === 'object') return req.body;
    if (typeof req.body === 'string') {
      if (Buffer.byteLength(req.body) > MAX_BODY_BYTES) {
        throw new ApiError(413, 'payload_too_large', 'Body terlalu besar.');
      }
      try { return JSON.parse(req.body); }
      catch { throw new ApiError(400, 'invalid_request', 'JSON tidak valid.'); }
    }
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) {
      throw new ApiError(413, 'payload_too_large', 'Body terlalu besar.');
    }
    chunks.push(chunk);
  }
  try { return JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}'); }
  catch { throw new ApiError(400, 'invalid_request', 'JSON tidak valid.'); }
}
function clientIp(req) {
  const fwd = req.headers && req.headers['x-forwarded-for'];
  if (typeof fwd === 'string' && fwd) return fwd.split(',')[0].trim();
  return (req.socket && req.socket.remoteAddress) || 'unknown';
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
    if (idem !== undefined && (typeof idem !== 'string' || idem.length > 128)) {
      throw new ApiError(400, 'invalid_request', 'Idempotency-Key tidak valid.');
    }
    const input = validateBody(await readBody(req));
    const payload = await svc.translate(input, identity, clientIp(req), idem);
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
  const anyProvider = names.some((n) => svc.providers[n].configured);
  sendJson(res, 200, {
    ok: svc.config.enabled && svc.config.authConfigured && anyProvider &&
      svc.store.mode !== 'invalid' &&
      !(svc.config.upstash && !svc.config.identitySecret),
    enabled: svc.config.enabled,
    authConfigured: svc.config.authConfigured,
    allowAnonymous: svc.config.allowAnonymous,
    store: svc.store.mode,
    identityHash: svc.config.identitySecret ? 'hmac' : 'hmac-ephemeral',
    cache: svc.config.cacheEnabled && svc.config.cacheHmacSecret
      ? 'hmac' : 'off',
    providers: svc.breakers.snapshot(names).map((p) => ({
      ...p, configured: Boolean(svc.providers[p.name].configured),
    })),
  }, { 'cache-control': 'public, s-maxage=15' });
}

module.exports = {
  LANGUAGES, LANG_CODES, MAX_SEGMENTS, MAX_CHARS, ApiError,
  readConfig, validateBody, protectPlaceholders, restorePlaceholders,
  createJwksVerifier, createStore, createBreakers, createProviders,
  createService, handleTranslate, handleLanguages, handleHealth,
  isOwnerLingva, isSafeOutboundUrl, isPrivateHost,
  MAX_CACHE_TTL_SECONDS, MAX_OUTPUT_SEGMENT_CHARS,
};
