'use strict';
/*
 * Hutatsu Vercel V5 — panel admin owner-only READ-ONLY (C1, paket
 * merge-aman). Mutasi C2 TIDAK ikut paket ini (gerbang owner).
 *
 * Gate berlapis fail-closed, urutan wajib:
 * 1. Rate limit IP sebelum panggilan upstream apa pun.
 * 2. getUser() server-side (GET /auth/v1/user) memvalidasi token cookie.
 * 3. MFA wajib: klaim aal JWT yang SUDAH tervalidasi getUser() harus
 *    'aal2' DAN user punya faktor TOTP terverifikasi. Sesi password-saja
 *    (aal1) ditolak di server, bukan hanya disembunyikan UI.
 * 4. Allowlist UUID admin_users dibaca memakai JWT user SENDIRI
 *    (publishable key + Bearer user, RLS select-baris-sendiri + restrictive
 *    aal2). Pencabutan baris berlaku request berikutnya.
 * 5. BARU sesudah lolos 1-4 secret key dipakai membaca data. Secret key
 *    server-only env SUPABASE_SECRET_KEY (Production saja; absen di
 *    Preview => semua route admin 503 fail-closed). Satu-satunya
 *    pemakaian secret sesudah keputusan gate adalah insert audit log
 *    (termasuk denied): keputusan otorisasi sendiri tidak pernah memakai
 *    secret, dan data tidak pernah dibaca untuk request yang ditolak.
 *
 * Data read-only termasking, kolom eksplisit (tidak pernah select *):
 * email sebagian, UUID sebagian, nama profil sebagian, pairing tanpa
 * code/tv_secret/app_secret/tracker_blob, statistik agregat hitungan.
 * Audit log insert-only admin_audit_log: tanpa token/password/IP mentah
 * (IP di-HMAC memakai secret key), user-agent ringkas tersanitasi.
 * Gagal menulis audit untuk pembacaan data = 503, data tidak diberikan.
 *
 * Login pola V3: token hanya cookie __Host- httpOnly+Secure+SameSite=Strict
 * maks 1 jam, refresh tidak disimpan, token tak pernah ke JS browser.
 * Env publik hanya NEXT_PUBLIC_SUPABASE_URL + ..._PUBLISHABLE_KEY;
 * salah bentuk / secret-shaped di NEXT_PUBLIC_* mana pun = 503.
 * Fail-closed kecuali VERCEL_ENV=production; flag probe lokal/test
 * HUTATSU_ADMIN_ALLOW_NONPROD=1 tidak membuka Preview.
 * Rate limit in-memory per instance, TIDAK terdistribusi: WAF/rate
 * limit terdistribusi tetap gerbang cutover (lihat README).
 * Nol log buatan sendiri: token, email, password, kode MFA tidak dicatat.
 */
const crypto = require('node:crypto');
const net = require('node:net');

const COOKIE_NAME = '__Host-hutatsu_admin';
const JWT_RE = /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const MFA_CODE_RE = /^[0-9]{6}$/;
const MAX_BODY_BYTES = 4096;
const UPSTREAM_TIMEOUT_MS = 8000;
const PAGE_SIZE = 25;

const WINDOW_MS = 5 * 60 * 1000;
const LOGIN_MAX_PER_IP = 20;
const LOGIN_MAX_PER_EMAIL = 10;
const MFA_MAX_PER_IP = 20;
const MFA_MAX_PER_USER = 10;
const DATA_MAX_PER_IP = 60;
const DATA_MAX_PER_USER = 30;
const SESSION_MAX_PER_IP = 60;
const LOGOUT_MAX_PER_IP = 20;
const AUDIT_DENIED_UNAUTH_MAX_PER_IP = 5;
const AUDIT_DENIED_AUTH_MAX = 5;
const RATE_BUCKET_MAX = 10000;
const rateBuckets = new Map();

function pruneRateBucket(bucket, now) {
  while (bucket.hits.length && now - bucket.hits[0] >= bucket.windowMs) {
    bucket.hits.shift();
  }
}

// Eviction hanya bucket kedaluwarsa, lalu tertua yang TIDAK terkunci.
// Bucket yang sedang 429 tidak pernah di-reset oleh eviction (penyerang
// tidak bisa membanjiri bucket baru untuk membuka kunci bucketnya).
// JANGAN clear-all. Bila cap keras penuh bucket terkunci, kunci baru
// fail-closed 429. In-memory per instance: tidak terdistribusi.
function makeRateRoom(now) {
  if (rateBuckets.size < RATE_BUCKET_MAX) return true;
  for (const [key, bucket] of rateBuckets) {
    pruneRateBucket(bucket, now);
    if (!bucket.hits.length) rateBuckets.delete(key);
  }
  if (rateBuckets.size < RATE_BUCKET_MAX) return true;
  for (const [key, bucket] of rateBuckets) {
    if (rateBuckets.size < RATE_BUCKET_MAX) break;
    if (bucket.hits.length < bucket.max) rateBuckets.delete(key);
  }
  return rateBuckets.size < RATE_BUCKET_MAX;
}

function rateLimited(key, max, windowMs, now) {
  const existing = rateBuckets.get(key);
  if (existing) {
    rateBuckets.delete(key);
    existing.max = max;
    existing.windowMs = windowMs;
    pruneRateBucket(existing, now);
    if (existing.hits.length) {
      rateBuckets.set(key, existing);
      const limited = existing.hits.length >= max;
      if (!limited) existing.hits.push(now);
      return limited;
    }
    // Kedaluwarsa penuh: jatuh ke jalur bucket baru di bawah.
  }
  if (!makeRateRoom(now)) return true; // cap keras penuh: fail-closed 429
  rateBuckets.set(key, { hits: [now], max, windowMs });
  return false;
}

const SECRET_SHAPED_VALUE_RE = /sb_secret_[A-Za-z0-9_-]{8,}|sb_publishable_[A-Za-z0-9_-]{8,}|sbp_[A-Za-z0-9]{4,}|eyJ[A-Za-z0-9_-]{20,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}(?:\.[A-Za-z0-9_-]{8,})?|GOCSPX-[A-Za-z0-9_-]{10,}|npm_[A-Za-z0-9]{20,}|pypi-[A-Za-z0-9_-]{10,}|hooks\.slack\.com\/services\/[A-Za-z0-9]+\/[A-Za-z0-9]+\/[A-Za-z0-9]+|-----BEGIN PGP [A-Z ]+-----|(?:[A-Za-z][A-Za-z0-9+.-]*:[/\\]{2,}(?:[^\s/@:]*:[^\s/@]*|[^\s/@:]+)@|(?<![A-Za-z0-9+.-])(?![Mm][Aa][Ii][Ll][Tt][Oo]:)[A-Za-z][A-Za-z0-9+.-]*:[/\\]?(?:[A-Za-z0-9._~%!$&()*+,=-]*:[A-Za-z0-9._~%!$&()*+,=-]*|[A-Za-z0-9._~%!$&()*+,=-]+)@)|(?:^|[\s'\"=(])[/\\]{2,}[^\s/@:]*:[^\s/@]*@|[Bb][Ee][Aa][Rr][Ee][Rr]\s+[A-Za-z0-9._-]{16,}|sk_live_[A-Za-z0-9]{4,}|sk_test_[A-Za-z0-9]{4,}|rk_live_[A-Za-z0-9]{4,}|rk_test_[A-Za-z0-9]{4,}|whsec_[A-Za-z0-9]{4,}|sk-proj-[A-Za-z0-9_-]{4,}|sk-ant-[A-Za-z0-9_-]{4,}|sk-[A-Za-z0-9]{16,}|ghp_[A-Za-z0-9]{16,}|github_pat_[A-Za-z0-9_]{16,}|gh[ousr]_[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|postgres(?:ql)?:\/\/[^\s\/:@]+:[^\s\/@]+@|mongodb(?:\+srv)?:\/\/[^\s\/:@]+:[^\s\/@]+@|rediss?:\/\/[^\s\/:@]+:[^\s\/@]+@|AIza[0-9A-Za-z_-]{10,}|xai-[A-Za-z0-9]{8,}|hf_[A-Za-z0-9]{16,}|glpat-[A-Za-z0-9_-]{10,}|SG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}|ya29\.[A-Za-z0-9_-]{10,}|xox[baprs]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|discord(?:app)?\.com\/api\/webhooks\/[0-9]+\/[A-Za-z0-9_-]+|[A-Za-z0-9_-]{24,}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{27,}|mfa\.[A-Za-z0-9_-]{20,}|[0-9]{8,10}:AA[A-Za-z0-9_-]{30,}|shp(?:at|ca|pa|ss)_[A-Za-z0-9_-]{16,}|dop_v1_[A-Za-z0-9_-]{16,}|lin_api_[A-Za-z0-9_-]{16,}|ntn_[A-Za-z0-9_-]{16,}|hv[sb]\.[A-Za-z0-9_-]{16,}|xapp-[A-Za-z0-9-]{10,}|gl(?:rt|dt|soat)-[A-Za-z0-9_-]{10,}|(?<![A-Za-z0-9])re_[A-Za-z0-9_-]{16,}|sq0(?:atp|csp)-[A-Za-z0-9_-]{16,}|AGE-SECRET-KEY-[A-Za-z0-9]{16,}|(?<![A-Za-z0-9])SK[0-9a-fA-F]{32}|(?<![A-Za-z0-9_])secret_[A-Za-z0-9]{16,}|(?:AccountKey|SharedAccessKey)\s*=\s*[\"\']?[A-Za-z0-9+/]{16,}={0,2}|api[-_]?key[\"']?\s*(?:=\s*[\"']?[A-Za-z0-9._-]{8,}|:\s*[\"']?(?!cfg\.)[A-Za-z0-9._-]{8,})|[Bb][Aa][Ss][Ii][Cc]\s+[A-Za-z0-9+/]{8,}={0,2}/i;
const CONTROL_CHAR_RE = /[\u0000-\u001f\u007f-\u009f\u00ad\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\ufeff\ufff0-\ufff8\u{e0001}\u{e0020}-\u{e007f}\u{e0100}-\u{e01ef}]/u;
const SECRET_SHAPED_NAME_RE = /(SECRET|SERVICE[_-]?ROLE|PRIVATE|PASSWORD|PASSWD|TOKEN|CREDENTIAL|ENCRYPTION|API[_-]?KEY|AUTH|KEY|DSN|WEBHOOK|SIGNING|JWT|SESSION|BEARER|PWD|PASS|CERT|SALT|SEED|SERVICE|ACCESS|ADMIN|CONNECTION|DB[_-]?URL|BOT|MASTER)/i;
// Pindai NEXT_PUBLIC sesudah NFKD + buang spasi/invisible luas:
// NFKD (bukan NFKC) mengurai huruf precomposed menjadi huruf
// polos + combining mark sebelum Mn/Me/Cf dibuang, jadi huruf
// beraksen satu codepoint tidak menyamarkan token secret.
// fullwidth, spasi di tengah token, ZWSP/bidi/word-joiner/variation
// selector (termasuk astral E0100-E01EF), tag E0001/E0020-E007F,
// FFF0-FFF8, dan semua Mn/Me/Cf (unicode property) tidak
// menyamarkan nilai/nama secret-shaped.
const INVISIBLE_CHAR_RE = /(?:[\s\u0000-\u001f\u007f-\u009f\u00ad\u034f\u061c\u115f\u1160\u17b4\u17b5\u180b-\u180f\u200b-\u200f\u2028\u2029\u202a-\u202e\u2060-\u206f\u2800\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\ufff8\u{e0001}\u{e0020}-\u{e007f}\u{e0100}-\u{e01ef}]|\p{Mn}|\p{Me}|\p{Cf})/gu;
function normalizedForScan(value) {
  return value.normalize('NFKD').replace(INVISIBLE_CHAR_RE, '');
}

function readEnv(env) {
  const e = env || {};
  // Fail-closed kecuali Production Vercel. Flag probe hanya membuka
  // lokal/test (VERCEL_ENV absen/development/test); Preview dan nilai
  // lain tetap mati walau flag ikut terpasang.
  const probeAllowed = e.HUTATSU_ADMIN_ALLOW_NONPROD === '1' &&
    (e.VERCEL_ENV === undefined || e.VERCEL_ENV === 'development' ||
      e.VERCEL_ENV === 'test');
  if (e.VERCEL_ENV !== 'production' && !probeAllowed) return null;
  const url = e.NEXT_PUBLIC_SUPABASE_URL;
  const key = e.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  const secret = e.SUPABASE_SECRET_KEY;
  if (typeof url !== 'string' || typeof key !== 'string' ||
      typeof secret !== 'string') return null;
  // Secret tidak boleh menyamar di nama publik mana pun (ter-inline ke
  // browser): nama berbentuk secret atau nilai berbentuk secret pada
  // NEXT_PUBLIC_* apa pun ditolak, bukan hanya dua nama Supabase.
  for (const [name, value] of Object.entries(e)) {
    // Nama env berkontrol/bidi/ZWSP ditolak di nama apa pun: nama
    // menyamar tidak boleh lolos dari pindai NEXT_PUBLIC_* di bawah.
    if (CONTROL_CHAR_RE.test(name)) return null;
    const normalizedName = normalizedForScan(name);
    if (!normalizedName.startsWith('NEXT_PUBLIC_')) continue;
    // Nama publik menyamar (fullwidth/spasi/invisible) ditolak:
    // hanya bentuk ASCII persis yang boleh jadi NEXT_PUBLIC_*.
    if (normalizedName !== name) return null;
    // KEY ditolak kecuali akhiran persis _PUBLISHABLE_KEY (satu-satunya
    // kunci publik yang sah); sisa nama tetap dipindai utuh.
    const nameForCheck = normalizedName.endsWith('_PUBLISHABLE_KEY')
      ? normalizedName.slice(0,
          normalizedName.length - '_PUBLISHABLE_KEY'.length)
      : normalizedName;
    if (SECRET_SHAPED_NAME_RE.test(nameForCheck)) return null;
    if (typeof value !== 'string' || !value) continue;
    if (CONTROL_CHAR_RE.test(value)) return null;
    // Spasi apa pun di nilai publik ditolak (bukan hanya URL/kunci).
    if (/\s/.test(value)) return null;
    const normalizedValue = normalizedForScan(value);
    if (value === secret || normalizedValue === secret) return null;
    // Satu-satunya pengecualian nilai: publishable key persis di nama
    // persisnya. Salinan publishable di nama publik lain tetap ditolak.
    const isPublishable = name === 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY' &&
      value === key;
    if (!isPublishable && SECRET_SHAPED_VALUE_RE.test(normalizedValue)) {
      return null;
    }
  }
  // Whitespace di URL/kedua kunci ditolak (parser URL menelan sebagian).
  if (/\s/.test(url) || /\s/.test(key) || /\s/.test(secret)) return null;
  // Karakter kontrol C0/C1, bidi, dan zero-width di URL/kunci juga
  // ditolak:
  // parser/header bisa menelan atau memotongnya diam-diam.
  if (CONTROL_CHAR_RE.test(url) || CONTROL_CHAR_RE.test(key) ||
      CONTROL_CHAR_RE.test(secret)) return null;
  // Fullwidth/invisible luas di URL/kedua kunci juga ditolak:
  // bentuk ternormalisasi harus sama persis dengan aslinya.
  if (normalizedForScan(url) !== url || normalizedForScan(key) !== key ||
      normalizedForScan(secret) !== secret) return null;
  let parsed;
  try { parsed = new URL(url); } catch (_) { return null; }
  if (parsed.protocol !== 'https:') return null;
  if (!/^[a-z0-9-]+\.supabase\.co$/.test(parsed.hostname)) return null;
  if (parsed.port) return null; // port eksplisit ditolak fail-closed
  if (parsed.pathname !== '/' && parsed.pathname !== '') return null;
  if (parsed.search || parsed.hash || parsed.username || parsed.password) return null;
  // Hanya publishable key di nama publik. Secret/service key ditolak.
  if (!key.startsWith('sb_publishable_') || key.length <= 20) return null;
  // Secret key server-only: hanya bentuk sb_secret_ (legacy service-role
  // JWT ditolak), wajib ada — absen di Preview => admin mati 503.
  if (!secret.startsWith('sb_secret_') || secret.length <= 20) return null;
  if (secret === key) return null;
  return { base: parsed.origin, key, secret };
}

function sendJson(res, status, body, extraHeaders) {
  res.statusCode = status;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('Referrer-Policy', 'no-referrer');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('Content-Security-Policy',
    "default-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'");
  if (extraHeaders) {
    for (const [name, value] of Object.entries(extraHeaders)) res.setHeader(name, value);
  }
  res.end(JSON.stringify(body));
}

function ipFromHeader(value) {
  if (typeof value !== 'string') return null;
  const first = value.split(',')[0].trim();
  if (!first || first.length > 45) return null;
  return net.isIP(first) ? first : null;
}

// Header platform didahulukan: x-vercel-forwarded-for diisi edge
// Vercel, lalu x-real-ip, baru x-forwarded-for. Nilai bukan-IP
// diabaikan ke header berikutnya. Hanya aman di belakang edge Vercel.
function clientIp(req) {
  return ipFromHeader(req.headers['x-vercel-forwarded-for']) ||
    ipFromHeader(req.headers['x-real-ip']) ||
    ipFromHeader(req.headers['x-forwarded-for']) ||
    (req.socket && req.socket.remoteAddress) || 'unknown';
}

// Anti-CSRF POST: Origin wajib ada dan same-host; Sec-Fetch-Site bila
// ada wajib same-origin/same-site. Cookie SameSite=Strict lapisan kedua.
function originOk(req) {
  const site = req.headers['sec-fetch-site'];
  if (site && site !== 'same-origin' && site !== 'same-site') return false;
  const origin = req.headers.origin;
  const host = req.headers.host;
  if (!origin || !host) return false;
  let parsed;
  try { parsed = new URL(origin); } catch (_) { return false; }
  if (parsed.host !== host) return false;
  if (parsed.protocol === 'https:') return true;
  return parsed.protocol === 'http:' &&
    (parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1');
}

function fetchSiteOk(req) {
  const site = req.headers['sec-fetch-site'];
  return !site || site === 'same-origin' || site === 'same-site';
}

function readBody(req) {
  return new Promise((resolve) => {
    if (req.body && typeof req.body === 'object') return resolve(req.body);
    if (typeof req.body === 'string') {
      try { return resolve(JSON.parse(req.body)); } catch (_) { return resolve(null); }
    }
    const type = String(req.headers['content-type'] || '');
    if (!type.startsWith('application/json')) return resolve(null);
    let size = 0;
    let text = '';
    let done = false;
    const finish = (value) => { if (!done) { done = true; resolve(value); } };
    // Tanpa Buffer: setEncoding membuat chunk string UTF-8 utuh
    // (multibyte terbelah antar-chunk ditangani decoder stream);
    // ukuran tetap dihitung byte UTF-8 per code point.
    if (typeof req.setEncoding === 'function') req.setEncoding('utf8');
    req.on('data', (chunk) => {
      const piece = String(chunk);
      for (const ch of piece) {
        const code = ch.codePointAt(0);
        size += code < 128 ? 1 : code < 2048 ? 2
          : code < 65536 ? 3 : 4;
      }
      if (size > MAX_BODY_BYTES) { finish(null); req.destroy(); return; }
      text += piece;
    });
    req.on('end', () => {
      try { finish(JSON.parse(text)); }
      catch (_) { finish(null); }
    });
    req.on('error', () => finish(null));
  });
}

function sessionToken(req) {
  const header = req.headers.cookie;
  if (typeof header !== 'string') return null;
  for (const part of header.split(';')) {
    const eq = part.indexOf('=');
    if (eq < 0) continue;
    if (part.slice(0, eq).trim() !== COOKIE_NAME) continue;
    const value = part.slice(eq + 1).trim();
    if (value.length > 4096 || !JWT_RE.test(value)) return null;
    return value;
  }
  return null;
}

function sessionCookie(value, maxAgeSeconds) {
  return COOKIE_NAME + '=' + value +
    '; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=' + maxAgeSeconds;
}

async function upstreamJson(fetchImpl, url, options) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), UPSTREAM_TIMEOUT_MS);
  try {
    const res = await fetchImpl(url, Object.assign({}, options, { signal: controller.signal }));
    let data = null;
    try { data = await res.json(); } catch (_) { data = null; }
    const contentRange = res.headers && typeof res.headers.get === 'function'
      ? res.headers.get('content-range') : null;
    return { ok: res.ok, status: res.status, data, contentRange };
  } catch (_) {
    return { ok: false, status: 0, data: null, contentRange: null };
  } finally {
    clearTimeout(timer);
  }
}

// getUser server-side: token dicek ke Auth, bukan dipercaya dari cookie.
// rejected = penolakan tegas 401/403 (cookie boleh dihapus);
// gangguan 5xx/network/respons cacat = 503, cookie JANGAN dihapus.
async function getUser(cfg, token, fetchImpl) {
  const res = await upstreamJson(fetchImpl, cfg.base + '/auth/v1/user', {
    method: 'GET',
    headers: { apikey: cfg.key, Authorization: 'Bearer ' + token },
  });
  if (res.ok && res.data && typeof res.data.id === 'string' && UUID_RE.test(res.data.id)) {
    return { user: res.data, rejected: false };
  }
  return { user: null, rejected: res.status === 401 || res.status === 403 };
}

// Klaim JWT hanya dibaca SESUDAH getUser() memvalidasi token ke Auth.
// Ini satu-satunya pemakaian Buffer di paket (checker allowlist
// konteks persis ini); Buffer/TextDecoder/.reverse() lain terlarang
// agar string tidak disusun dari base64/byte/balikan literal.
function jwtClaims(token) {
  try {
    const payload = token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    const claims = JSON.parse(Buffer.from(payload, 'base64').toString('utf8'));
    return claims && typeof claims === 'object' ? claims : null;
  } catch (_) {
    return null;
  }
}

function verifiedTotpFactor(user) {
  const factors = user && Array.isArray(user.factors) ? user.factors : [];
  return factors.find((f) => f && f.factor_type === 'totp' &&
    f.status === 'verified' && typeof f.id === 'string' && UUID_RE.test(f.id)) || null;
}

function sanitizeText(value, max) {
  if (typeof value !== 'string') return '';
  const clean = value.replace(
    /[\u0000-\u001f\u007f-\u009f\u00ad\u061c\u180e\u200b-\u200f\u2028\u2029\u202a-\u202e\u2060-\u2064\u2066-\u2069\ufeff]/g,
    '').trim();
  return [...clean].slice(0, max || 80).join('');
}

function maskEmail(value) {
  if (typeof value !== 'string') return '***';
  const at = value.lastIndexOf('@');
  if (at < 1 || at === value.length - 1) return '***';
  const local = value.slice(0, at);
  const domain = value.slice(at + 1);
  const dot = domain.lastIndexOf('.');
  const host = dot > 0 ? domain.slice(0, dot) : domain;
  const tld = dot > 0 ? domain.slice(dot) : '';
  return [...local][0] + '***@' + [...host][0] + '***' + tld;
}

function maskUuid(value) {
  if (typeof value !== 'string' || !UUID_RE.test(value)) return '***';
  return value.slice(0, 8) + '…' + value.slice(-4);
}

function maskName(value) {
  const clean = sanitizeText(value, 80);
  if (!clean) return '***';
  return [...clean][0] + '***';
}

function ipHash(cfg, req) {
  // HMAC dengan secret key: hash IP tidak bisa di-brute-force offline
  // dari ruang IPv4. IP mentah tidak pernah disimpan/dikirim.
  return crypto.createHmac('sha256', cfg.secret)
    .update('hutatsu-admin-ip:' + clientIp(req)).digest('hex');
}

// Insert-only audit. Payload dibangun tetap di server; tidak ada field
// dari browser yang diteruskan. Mengembalikan true bila tercatat.
async function writeAudit(cfg, fetchImpl, req, entry) {
  const res = await upstreamJson(fetchImpl, cfg.base + '/rest/v1/admin_audit_log', {
    method: 'POST',
    headers: {
      apikey: cfg.secret,
      Authorization: 'Bearer ' + cfg.secret,
      'Content-Type': 'application/json',
      Prefer: 'return=minimal',
    },
    body: JSON.stringify({
      actor_user_id: entry.actorId || null,
      action: entry.action,
      target_type: entry.targetType || null,
      target_id: entry.targetId || null,
      reason: null,
      result: entry.result,
      ip_hash: ipHash(cfg, req),
      user_agent: sanitizeText(String(req.headers['user-agent'] || ''), 160) || null,
    }),
  });
  return res.ok;
}

// Audit denied tanpa aktor terotentikasi dibatasi bucket terpisah yang
// lebih ketat (5/5 menit/IP) agar banjir login gagal tidak membanjiri
// audit log; respons penolakan sendiri tidak berubah saat bucket penuh.
async function writeUnauthDeniedAudit(cfg, fetchImpl, req, now, entry) {
  if (rateLimited('admin-audit-denied-unauth-ip:' + clientIp(req),
      AUDIT_DENIED_UNAUTH_MAX_PER_IP, WINDOW_MS, now)) return false;
  return writeAudit(cfg, fetchImpl, req, entry);
}

// Audit denied terautentikasi (MFA gagal, aal1, bukan allowlist) juga
// masuk bucket ketat terpisah per user DAN per IP (5/5 menit): akun
// sah yang ditolak tidak bisa membanjiri audit log, dan rotasi IP
// atau rotasi akun sama-sama mentok. Respons penolakan tidak berubah.
async function writeAuthDeniedAudit(cfg, fetchImpl, req, now, entry) {
  if (rateLimited('admin-audit-denied-auth-user:' + entry.actorId,
      AUDIT_DENIED_AUTH_MAX, WINDOW_MS, now)) return false;
  if (rateLimited('admin-audit-denied-auth-ip:' + clientIp(req),
      AUDIT_DENIED_AUTH_MAX, WINDOW_MS, now)) return false;
  return writeAudit(cfg, fetchImpl, req, entry);
}

/*
 * Gate penuh untuk pembacaan data. Mengembalikan salah satu:
 * { ok:true, user } | { ok:false, status, error, actorId, auditAction }
 * status 401 login_required / 403 forbidden / 503 unavailable.
 * Denied (aal1, bukan allowlist) diaudit pemanggil sebagai 'denied'.
 */
async function adminGate(cfg, token, fetchImpl, now) {
  if (!token) return { ok: false, status: 401, error: 'login_required', actorId: null };
  const { user, rejected } = await getUser(cfg, token, fetchImpl);
  if (!user) {
    if (!rejected) return { ok: false, status: 503, error: 'unavailable', actorId: null };
    return { ok: false, status: 401, error: 'login_required', actorId: null, clearCookie: true };
  }
  const claims = jwtClaims(token);
  const expOk = claims && typeof claims.exp === 'number' && claims.exp * 1000 > now;
  const subOk = claims && claims.sub === user.id;
  if (!expOk || !subOk || claims.aal !== 'aal2' || !verifiedTotpFactor(user)) {
    return { ok: false, status: 403, error: 'forbidden', actorId: user.id, denied: 'mfa' };
  }
  // Allowlist memakai JWT user sendiri (RLS), BUKAN secret key.
  const allow = await upstreamJson(fetchImpl,
    cfg.base + '/rest/v1/admin_users?select=user_id&user_id=eq.' +
      encodeURIComponent(user.id) + '&limit=1', {
      method: 'GET',
      headers: { apikey: cfg.key, Authorization: 'Bearer ' + token },
    });
  if (!allow.ok || !Array.isArray(allow.data)) {
    // Tabel belum diterapkan / gangguan: fail-closed 503, bukan lolos.
    return { ok: false, status: 503, error: 'unavailable', actorId: user.id };
  }
  if (!allow.data.some((row) => row && row.user_id === user.id)) {
    return { ok: false, status: 403, error: 'forbidden', actorId: user.id, denied: 'allowlist' };
  }
  return { ok: true, user };
}

function depsOf(deps) {
  return {
    fetch: (deps && deps.fetch) || globalThis.fetch,
    env: (deps && deps.env) || process.env,
    now: (deps && deps.now) || Date.now(),
  };
}

async function handleLogin(req, res, deps) {
  const { fetch: fetchImpl, env, now } = depsOf(deps);
  if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
  if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
  if (rateLimited('admin-login-ip:' + clientIp(req), LOGIN_MAX_PER_IP, WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
  }
  const cfg = readEnv(env);
  if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
  const body = await readBody(req);
  const email = body && typeof body.email === 'string' ? body.email.trim() : '';
  const password = body && typeof body.password === 'string' ? body.password : '';
  if (!email || email.length > 254 || !password || password.length > 256) {
    return sendJson(res, 401, { error: 'login_failed' });
  }
  const emailKey = crypto.createHash('sha256').update(email.toLowerCase()).digest('hex');
  if (rateLimited('admin-login-email:' + emailKey, LOGIN_MAX_PER_EMAIL, WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
  }
  const upstream = await upstreamJson(
    fetchImpl, cfg.base + '/auth/v1/token?grant_type=password', {
      method: 'POST',
      headers: { apikey: cfg.key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password }),
    });
  const token = upstream.data && upstream.data.access_token;
  if (!upstream.ok || typeof token !== 'string' || !JWT_RE.test(token)) {
    if (upstream.status === 0 || upstream.status >= 500 || upstream.ok) {
      return sendJson(res, 503, { error: 'unavailable' });
    }
    await writeUnauthDeniedAudit(cfg, fetchImpl, req, now,
      { actorId: null, action: 'denied', targetType: 'login', result: 'denied' });
    return sendJson(res, 401, { error: 'login_failed' });
  }
  const { user } = await getUser(cfg, token, fetchImpl);
  if (!user) return sendJson(res, 503, { error: 'unavailable' });
  const audited = await writeAudit(cfg, fetchImpl, req,
    { actorId: user.id, action: 'login', result: 'ok' });
  if (!audited) return sendJson(res, 503, { error: 'unavailable' });
  let maxAge = Number(upstream.data.expires_in) || 3600;
  maxAge = Math.max(60, Math.min(3600, Math.floor(maxAge)));
  // Sesi password = aal1: cookie ini saja TIDAK membuka data admin.
  // Refresh token tidak disimpan; token tidak masuk body respons.
  return sendJson(res, 200, { ok: true, mfa_required: true },
    { 'Set-Cookie': sessionCookie(token, maxAge) });
}

async function handleMfa(req, res, deps) {
  const { fetch: fetchImpl, env, now } = depsOf(deps);
  if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
  if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
  if (rateLimited('admin-mfa-ip:' + clientIp(req), MFA_MAX_PER_IP, WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
  }
  const cfg = readEnv(env);
  if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
  const token = sessionToken(req);
  if (!token) return sendJson(res, 401, { error: 'login_required' });
  const { user, rejected } = await getUser(cfg, token, fetchImpl);
  if (!user) {
    if (!rejected) return sendJson(res, 503, { error: 'unavailable' });
    return sendJson(res, 401, { error: 'login_required' },
      { 'Set-Cookie': sessionCookie('', 0) });
  }
  if (rateLimited('admin-mfa-user:' + user.id, MFA_MAX_PER_USER, WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
  }
  const claims = jwtClaims(token);
  if (claims && claims.aal === 'aal2' && verifiedTotpFactor(user)) {
    return sendJson(res, 200, { ok: true });
  }
  const factor = verifiedTotpFactor(user);
  const body = await readBody(req);
  const code = body && typeof body.code === 'string' ? body.code.trim() : '';
  if (!factor || !MFA_CODE_RE.test(code)) {
    await writeAuthDeniedAudit(cfg, fetchImpl, req, now,
      { actorId: user.id, action: 'denied', targetType: 'mfa', result: 'denied' });
    return sendJson(res, 403, { error: 'forbidden' });
  }
  const challenge = await upstreamJson(fetchImpl,
    cfg.base + '/auth/v1/factors/' + encodeURIComponent(factor.id) + '/challenge', {
      method: 'POST',
      headers: {
        apikey: cfg.key, Authorization: 'Bearer ' + token,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({}),
    });
  const challengeId = challenge.data && challenge.data.id;
  if (!challenge.ok || typeof challengeId !== 'string' || !UUID_RE.test(challengeId)) {
    if (challenge.status === 0 || challenge.status >= 500) {
      return sendJson(res, 503, { error: 'unavailable' });
    }
    await writeAuthDeniedAudit(cfg, fetchImpl, req, now,
      { actorId: user.id, action: 'denied', targetType: 'mfa', result: 'denied' });
    return sendJson(res, 403, { error: 'forbidden' });
  }
  const verify = await upstreamJson(fetchImpl,
    cfg.base + '/auth/v1/factors/' + encodeURIComponent(factor.id) + '/verify', {
      method: 'POST',
      headers: {
        apikey: cfg.key, Authorization: 'Bearer ' + token,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ challenge_id: challengeId, code }),
    });
  const nextToken = verify.data && verify.data.access_token;
  if (!verify.ok || typeof nextToken !== 'string' || !JWT_RE.test(nextToken)) {
    if (verify.status === 0 || verify.status >= 500 || verify.ok) {
      return sendJson(res, 503, { error: 'unavailable' });
    }
    await writeAuthDeniedAudit(cfg, fetchImpl, req, now,
      { actorId: user.id, action: 'denied', targetType: 'mfa', result: 'denied' });
    return sendJson(res, 403, { error: 'forbidden' });
  }
  // Token baru wajib benar-benar aal2; kalau tidak, jangan ganti cookie.
  const nextClaims = jwtClaims(nextToken);
  if (!nextClaims || nextClaims.aal !== 'aal2' || nextClaims.sub !== user.id) {
    return sendJson(res, 503, { error: 'unavailable' });
  }
  const audited = await writeAudit(cfg, fetchImpl, req,
    { actorId: user.id, action: 'mfa_verify', result: 'ok' });
  if (!audited) return sendJson(res, 503, { error: 'unavailable' });
  let maxAge = Number(verify.data.expires_in) || 3600;
  maxAge = Math.max(60, Math.min(3600, Math.floor(maxAge)));
  return sendJson(res, 200, { ok: true },
    { 'Set-Cookie': sessionCookie(nextToken, maxAge) });
}

async function handleLogout(req, res, deps) {
  const { fetch: fetchImpl, env, now } = depsOf(deps);
  if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
  if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
  if (rateLimited('admin-logout-ip:' + clientIp(req), LOGOUT_MAX_PER_IP, WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' },
      { 'Retry-After': '300', 'Set-Cookie': sessionCookie('', 0) });
  }
  const cfg = readEnv(env);
  const token = sessionToken(req);
  if (cfg && token) {
    const { user } = await getUser(cfg, token, fetchImpl);
    // scope=local wajib: sesi HP/TV owner tidak ikut tercabut.
    await upstreamJson(fetchImpl, cfg.base + '/auth/v1/logout?scope=local', {
      method: 'POST',
      headers: { apikey: cfg.key, Authorization: 'Bearer ' + token },
    });
    // Audit logout tidak memblokir pembersihan cookie bila gagal.
    const entry = {
      actorId: user ? user.id : null, action: 'logout',
      result: user ? 'ok' : 'denied',
    };
    if (user) await writeAudit(cfg, fetchImpl, req, entry);
    else await writeUnauthDeniedAudit(cfg, fetchImpl, req, now, entry);
  }
  return sendJson(res, 200, { ok: true }, { 'Set-Cookie': sessionCookie('', 0) });
}

// Tahap sesi untuk UI saja; tidak mengembalikan data dan tidak diaudit.
// Otorisasi data tetap gate penuh di tiap endpoint data.
async function handleSession(req, res, deps) {
  const { fetch: fetchImpl, env, now } = depsOf(deps);
  if (req.method !== 'GET') return sendJson(res, 405, { error: 'method_not_allowed' });
  if (!fetchSiteOk(req)) return sendJson(res, 403, { error: 'forbidden' });
  if (rateLimited('admin-session-ip:' + clientIp(req), SESSION_MAX_PER_IP, WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
  }
  const cfg = readEnv(env);
  if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
  const token = sessionToken(req);
  if (!token) return sendJson(res, 200, { stage: 'login' });
  const gate = await adminGate(cfg, token, fetchImpl, now);
  if (gate.ok) return sendJson(res, 200, { stage: 'ready' });
  if (gate.status === 503) return sendJson(res, 503, { error: 'unavailable' });
  if (gate.status === 401) {
    const headers = gate.clearCookie ? { 'Set-Cookie': sessionCookie('', 0) } : undefined;
    return sendJson(res, 200, { stage: 'login' }, headers);
  }
  return sendJson(res, 200, { stage: gate.denied === 'mfa' ? 'mfa' : 'denied' });
}

function pageOf(req) {
  try {
    const query = String(req.url || '').split('?')[1] || '';
    const page = Number(new URLSearchParams(query).get('page') || '1');
    if (!Number.isInteger(page) || page < 1 || page > 1000) return null;
    return page;
  } catch (_) {
    return null;
  }
}

// Pembacaan data sesudah gate: secret key, kolom eksplisit, termasking
// di pemanggil. Kegagalan upstream = 503, bukan data sebagian palsu.
async function secretGet(cfg, fetchImpl, path) {
  return upstreamJson(fetchImpl, cfg.base + path, {
    method: 'GET',
    headers: { apikey: cfg.secret, Authorization: 'Bearer ' + cfg.secret },
  });
}

async function secretCount(cfg, fetchImpl, path) {
  const res = await upstreamJson(fetchImpl, cfg.base + path, {
    method: 'GET',
    headers: {
      apikey: cfg.secret,
      Authorization: 'Bearer ' + cfg.secret,
      Prefer: 'count=exact',
      'Range-Unit': 'items',
      Range: '0-0',
    },
  });
  if (!res.ok || typeof res.contentRange !== 'string') return null;
  const total = Number(res.contentRange.split('/')[1]);
  return Number.isInteger(total) && total >= 0 ? total : null;
}

function makeDataHandler(action, load) {
  return async function handleData(req, res, deps) {
    const { fetch: fetchImpl, env, now } = depsOf(deps);
    if (req.method !== 'GET') return sendJson(res, 405, { error: 'method_not_allowed' });
    if (!fetchSiteOk(req)) return sendJson(res, 403, { error: 'forbidden' });
    if (rateLimited('admin-data-ip:' + clientIp(req), DATA_MAX_PER_IP, WINDOW_MS, now)) {
      return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
    }
    const cfg = readEnv(env);
    if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
    const page = pageOf(req);
    if (page === null) return sendJson(res, 400, { error: 'bad_request' });
    const gate = await adminGate(cfg, sessionToken(req), fetchImpl, now);
    if (!gate.ok) {
      if (gate.denied) {
        await writeAuthDeniedAudit(cfg, fetchImpl, req, now, {
          actorId: gate.actorId, action: 'denied',
          targetType: gate.denied, result: 'denied',
        });
      }
      const headers = gate.clearCookie ? { 'Set-Cookie': sessionCookie('', 0) } : undefined;
      return sendJson(res, gate.status, { error: gate.error }, headers);
    }
    if (rateLimited('admin-data-user:' + gate.user.id, DATA_MAX_PER_USER, WINDOW_MS, now)) {
      return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
    }
    // Audit SEBELUM data diberikan: gagal audit = data tidak keluar.
    const audited = await writeAudit(cfg, fetchImpl, req,
      { actorId: gate.user.id, action, result: 'ok' });
    if (!audited) return sendJson(res, 503, { error: 'unavailable' });
    const payload = await load(cfg, fetchImpl, page);
    if (!payload) return sendJson(res, 503, { error: 'unavailable' });
    return sendJson(res, 200, payload);
  };
}

async function loadOverview(cfg, fetchImpl) {
  const counts = await Promise.all([
    secretCount(cfg, fetchImpl, '/rest/v1/profiles?select=id'),
    secretCount(cfg, fetchImpl, '/rest/v1/watch_rooms?select=code'),
    secretCount(cfg, fetchImpl, '/rest/v1/tv_pairings?select=id'),
    secretCount(cfg, fetchImpl, '/rest/v1/tv_pairings?select=id&status=eq.pending'),
    secretCount(cfg, fetchImpl, '/rest/v1/tv_pairings?select=id&status=eq.approved'),
    secretCount(cfg, fetchImpl, '/rest/v1/tv_pairings?select=id&status=eq.consumed'),
    secretCount(cfg, fetchImpl, '/rest/v1/admin_users?select=user_id'),
    secretCount(cfg, fetchImpl, '/rest/v1/admin_audit_log?select=id'),
  ]);
  if (counts.some((n) => n === null)) return null;
  return {
    profiles: counts[0],
    watch_rooms: counts[1],
    pairings: { total: counts[2], pending: counts[3], approved: counts[4], consumed: counts[5] },
    admins: counts[6],
    audit_rows: counts[7],
  };
}

async function loadUsers(cfg, fetchImpl, page) {
  const offset = (page - 1) * PAGE_SIZE;
  const [authRes, profileRes] = await Promise.all([
    secretGet(cfg, fetchImpl,
      '/auth/v1/admin/users?page=' + page + '&per_page=' + PAGE_SIZE),
    secretGet(cfg, fetchImpl,
      '/rest/v1/profiles?select=id,display_name,created_at' +
      '&order=created_at.desc&limit=' + PAGE_SIZE + '&offset=' + offset),
  ]);
  if (!authRes.ok || !authRes.data || !Array.isArray(authRes.data.users)) return null;
  if (!profileRes.ok || !Array.isArray(profileRes.data)) return null;
  return {
    page,
    users: authRes.data.users.map((u) => ({
      id: maskUuid(u && u.id),
      email: maskEmail(u && u.email),
      created_at: typeof (u && u.created_at) === 'string' ? u.created_at : null,
      last_sign_in_at: typeof (u && u.last_sign_in_at) === 'string' ? u.last_sign_in_at : null,
      email_confirmed: Boolean(u && u.email_confirmed_at),
      banned: Boolean(u && u.banned_until),
    })),
    profiles: profileRes.data.map((p) => ({
      id: maskUuid(p && p.id),
      display_name: maskName(p && p.display_name),
      created_at: typeof (p && p.created_at) === 'string' ? p.created_at : null,
    })),
  };
}

async function loadPairings(cfg, fetchImpl, page) {
  const offset = (page - 1) * PAGE_SIZE;
  // Kolom eksplisit tanpa code dan tanpa kolom secret pairing apa pun.
  const res = await secretGet(cfg, fetchImpl,
    '/rest/v1/tv_pairings?select=id,status,device_name,app_user_id,created_at,expires_at' +
    '&order=created_at.desc&limit=' + PAGE_SIZE + '&offset=' + offset);
  if (!res.ok || !Array.isArray(res.data)) return null;
  return {
    page,
    pairings: res.data.map((row) => ({
      id: maskUuid(row && row.id),
      status: sanitizeText(row && row.status, 32),
      device_name: sanitizeText(row && row.device_name, 80),
      app_user_id: maskUuid(row && row.app_user_id),
      created_at: typeof (row && row.created_at) === 'string' ? row.created_at : null,
      expires_at: typeof (row && row.expires_at) === 'number' ? row.expires_at : null,
    })),
  };
}

async function loadAudit(cfg, fetchImpl, page) {
  const offset = (page - 1) * PAGE_SIZE;
  const res = await secretGet(cfg, fetchImpl,
    '/rest/v1/admin_audit_log?select=id,actor_user_id,action,target_type,result,ip_hash,user_agent,created_at' +
    '&order=created_at.desc&limit=' + PAGE_SIZE + '&offset=' + offset);
  if (!res.ok || !Array.isArray(res.data)) return null;
  return {
    page,
    audit: res.data.map((row) => ({
      id: typeof (row && row.id) === 'number' ? row.id : null,
      actor: maskUuid(row && row.actor_user_id),
      action: sanitizeText(row && row.action, 32),
      target_type: sanitizeText(row && row.target_type, 32),
      result: sanitizeText(row && row.result, 16),
      ip_hash: typeof (row && row.ip_hash) === 'string'
        ? row.ip_hash.slice(0, 12) + '…' : null,
      user_agent: sanitizeText(row && row.user_agent, 160),
      created_at: typeof (row && row.created_at) === 'string' ? row.created_at : null,
    })),
  };
}

module.exports = {
  handleLogin,
  handleMfa,
  handleLogout,
  handleSession,
  handleOverview: makeDataHandler('overview_read', loadOverview),
  handleUsers: makeDataHandler('users_read', loadUsers),
  handlePairings: makeDataHandler('pairings_read', loadPairings),
  handleAudit: makeDataHandler('audit_read', loadAudit),
  _resetRate: () => rateBuckets.clear(),
  _readEnv: readEnv,
  _maskEmail: maskEmail,
  _maskUuid: maskUuid,
  _maskName: maskName,
  _jwtClaims: jwtClaims,
  _rateBucketCount: () => rateBuckets.size,
  _clientIp: clientIp,
  _rateLimited: rateLimited,
};
