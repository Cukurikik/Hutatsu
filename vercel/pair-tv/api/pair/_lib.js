'use strict';
/*
 * Hutatsu Vercel V3 — server routes pairing TV (paket merge-aman).
 *
 * Prinsip:
 * - Login web Supabase diproksi server: access token hanya hidup di cookie
 *   httpOnly, tidak pernah sampai ke JavaScript browser.
 * - Setiap aksi pair memvalidasi user lewat GET /auth/v1/user (getUser
 *   server-side), lalu meneruskan JWT user itu ke Edge Function pair-tv.
 * - Browser hanya mengirim kode 8 karakter. Body upstream dibangun ulang
 *   persis {action, code}; field lain dari browser (mis. user id) diabaikan.
 * - Respons info disanitasi: hanya deviceName yang diteruskan, field lain
 *   dari upstream dibuang. Secret pairing tidak pernah ke browser.
 * - Error kode salah/kedaluwarsa/sudah dipakai = status + body generik sama.
 * - Logout scope=local: hanya sesi web ini yang dicabut, sesi HP/TV user
 *   tidak ikut mati. Rate limit IP dicek sebelum getUser (session/info/
 *   approve) supaya banjir tanpa login tidak mengamplifikasi upstream.
 *   getUser ditolak tegas (401/403) != gangguan (5xx/network): gangguan
 *   menjawab 503 dan cookie sesi TIDAK dihapus.
 * - Env hanya nama publik Supabase URL/publishable. Env belum terpasang atau
 *   salah bentuk = fail-closed 503, bukan sukses palsu.
 * - Nol log buatan sendiri: kode, token, email, password tidak dicatat.
 */
const crypto = require('node:crypto');

const COOKIE_NAME = '__Host-hutatsu_pair';
const CODE_RE = /^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$/;
const JWT_RE = /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
const MAX_BODY_BYTES = 4096;
const UPSTREAM_TIMEOUT_MS = 8000;

// Rate limit anti tebak-kode. In-memory per instance function (lihat README:
// lapisan tambahan WAF/Upstash saat merge bila trafik menuntut).
const PAIR_WINDOW_MS = 5 * 60 * 1000;
const PAIR_MAX_PER_USER = 10;
const PAIR_MAX_PER_IP = 30;
const LOGIN_WINDOW_MS = 5 * 60 * 1000;
const LOGIN_MAX_PER_IP = 20;
const LOGIN_MAX_PER_EMAIL = 10;
const SESSION_WINDOW_MS = 5 * 60 * 1000;
const SESSION_MAX_PER_IP = 60;
const RATE_BUCKET_MAX = 10000;
const rateBuckets = new Map();

// Eviction L2: buang bucket kedaluwarsa dulu, lalu yang tertua (paling lama
// tidak dipakai) satu per satu. JANGAN clear-all: itu mereset semua hitungan
// rate limit sekaligus dan membuka jendela tebak-kode untuk semua penyerang.
function evictRateBuckets(now) {
  if (rateBuckets.size <= RATE_BUCKET_MAX) return;
  for (const [key, hits] of rateBuckets) {
    if (rateBuckets.size <= RATE_BUCKET_MAX) break;
    if (!hits.length || now - hits[hits.length - 1] >= SESSION_WINDOW_MS) {
      rateBuckets.delete(key);
    }
  }
  while (rateBuckets.size > RATE_BUCKET_MAX) {
    rateBuckets.delete(rateBuckets.keys().next().value);
  }
}

function rateLimited(key, max, windowMs, now) {
  let hits = rateBuckets.get(key);
  if (!hits) { hits = []; }
  else { rateBuckets.delete(key); } // segarkan urutan: eviction buang tertua
  rateBuckets.set(key, hits);
  while (hits.length && now - hits[0] >= windowMs) hits.shift();
  const limited = hits.length >= max;
  if (!limited) hits.push(now);
  evictRateBuckets(now);
  return limited;
}

function readEnv(env) {
  const url = (env && env.NEXT_PUBLIC_SUPABASE_URL) || '';
  const key = (env && env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY) || '';
  let parsed;
  try { parsed = new URL(url); } catch (_) { return null; }
  if (parsed.protocol !== 'https:') return null;
  if (!/^[a-z0-9-]+\.supabase\.co$/.test(parsed.hostname)) return null;
  if (parsed.pathname !== '/' && parsed.pathname !== '') return null;
  if (parsed.search || parsed.hash || parsed.username || parsed.password) return null;
  // Hanya publishable key. Secret/service key ditolak fail-closed.
  if (!key.startsWith('sb_publishable_') || key.length <= 20) return null;
  return { base: parsed.origin, key };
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

// L1 asumsi header platform: x-forwarded-for/x-real-ip hanya dipercaya
// karena di belakang edge Vercel yang menimpa/menambah header itu dari
// koneksi nyata. Di luar Vercel (proxy lain/direct) header ini bisa
// dipalsukan klien dan rate limit per IP bisa dilewati — lihat README.
function clientIp(req) {
  const xff = req.headers['x-forwarded-for'];
  if (typeof xff === 'string' && xff.trim()) return xff.split(',')[0].trim().slice(0, 64);
  const real = req.headers['x-real-ip'];
  if (typeof real === 'string' && real.trim()) return real.trim().slice(0, 64);
  return (req.socket && req.socket.remoteAddress) || 'unknown';
}

// Anti-CSRF: Origin wajib ada dan same-host; Sec-Fetch-Site bila ada wajib
// same-origin/same-site. Cookie SameSite=Lax adalah lapisan kedua.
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
  // http hanya untuk pengembangan lokal.
  return parsed.protocol === 'http:' &&
    (parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1');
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
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) { req.destroy(); resolve(null); return; }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
      catch (_) { resolve(null); }
    });
    req.on('error', () => resolve(null));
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
    '; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=' + maxAgeSeconds;
}

async function upstreamJson(fetchImpl, url, options) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), UPSTREAM_TIMEOUT_MS);
  try {
    const res = await fetchImpl(url, Object.assign({}, options, { signal: controller.signal }));
    let data = null;
    try { data = await res.json(); } catch (_) { data = null; }
    return { ok: res.ok, status: res.status, data };
  } catch (_) {
    return { ok: false, status: 0, data: null };
  } finally {
    clearTimeout(timer);
  }
}

// Validasi getUser server-side: token dicek ke server Auth, bukan dipercaya
// dari isi cookie. Hasil dibedakan tegas (M3):
// - { user }                  token sah.
// - { user: null, rejected }  Auth menolak tegas (401/403): sesi memang
//                             mati, cookie boleh dihapus.
// - { user: null, !rejected } gangguan upstream (5xx, network, timeout,
//                             respons cacat): jawab 503, cookie JANGAN
//                             dihapus — sesi user mungkin masih sah.
async function getUser(cfg, token, fetchImpl) {
  const res = await upstreamJson(fetchImpl, cfg.base + '/auth/v1/user', {
    method: 'GET',
    headers: { apikey: cfg.key, Authorization: 'Bearer ' + token },
  });
  if (res.ok && res.data && typeof res.data.id === 'string' && res.data.id) {
    return { user: res.data, rejected: false };
  }
  return { user: null, rejected: res.status === 401 || res.status === 403 };
}

function sanitizeDeviceName(value) {
  if (typeof value !== 'string') return '';
  // L3: selain kontrol C0/C1, buang bidi control (U+061C, U+200E/F,
  // U+202A-202E, U+2066-2069), zero-width (U+200B-200D, U+2060, U+FEFF),
  // pemisah baris/paragraf, soft hyphen, dan U+180E. Nama perangkat adalah
  // data dari TV: karakter itu bisa menyamarkan nama ("TV\u202E...") persis
  // saat user memutuskan approve.
  const clean = value.replace(
    /[\u0000-\u001f\u007f-\u009f\u00ad\u061c\u180e\u200b-\u200f\u2028\u2029\u202a-\u202e\u2060-\u2064\u2066-\u2069\ufeff]/g,
    '').trim();
  return [...clean].slice(0, 80).join('');
}

function normalizeCode(value) {
  if (typeof value !== 'string') return null;
  const code = value.replace(/[\s-]/g, '').toUpperCase();
  return CODE_RE.test(code) ? code : null;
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
  const cfg = readEnv(env);
  if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
  const body = await readBody(req);
  const email = body && typeof body.email === 'string' ? body.email.trim() : '';
  const password = body && typeof body.password === 'string' ? body.password : '';
  if (!email || email.length > 254 || !password || password.length > 256) {
    return sendJson(res, 401, { error: 'login_failed' });
  }
  const emailKey = crypto.createHash('sha256').update(email.toLowerCase()).digest('hex');
  if (rateLimited('login-ip:' + clientIp(req), LOGIN_MAX_PER_IP, LOGIN_WINDOW_MS, now) ||
      rateLimited('login-email:' + emailKey, LOGIN_MAX_PER_EMAIL, LOGIN_WINDOW_MS, now)) {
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
    // Gangguan upstream (5xx/network/respons cacat) bukan kredensial salah:
    // 503 jujur, jangan salahkan password user.
    if (upstream.status === 0 || upstream.status >= 500 || upstream.ok) {
      return sendJson(res, 503, { error: 'unavailable' });
    }
    // Generik: kredensial salah / email belum konfirmasi tidak dibedakan.
    return sendJson(res, 401, { error: 'login_failed' });
  }
  let maxAge = Number(upstream.data.expires_in) || 3600;
  maxAge = Math.max(60, Math.min(3600, Math.floor(maxAge)));
  // Refresh token sengaja tidak disimpan: sesi web pairing berumur pendek,
  // sesudah itu login lagi. Token tidak pernah masuk body respons.
  return sendJson(res, 200, { ok: true }, { 'Set-Cookie': sessionCookie(token, maxAge) });
}

async function handleLogout(req, res, deps) {
  const { fetch: fetchImpl, env } = depsOf(deps);
  if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
  if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
  const cfg = readEnv(env);
  const token = sessionToken(req);
  if (cfg && token) {
    // H1 scope=local WAJIB: default Supabase scope=global mencabut SEMUA
    // sesi user (HP, TV yang baru dipairing, dll), bukan hanya sesi web ini.
    await upstreamJson(fetchImpl, cfg.base + '/auth/v1/logout?scope=local', {
      method: 'POST',
      headers: { apikey: cfg.key, Authorization: 'Bearer ' + token },
    });
  }
  return sendJson(res, 200, { ok: true }, { 'Set-Cookie': sessionCookie('', 0) });
}

async function handleSession(req, res, deps) {
  const { fetch: fetchImpl, env, now } = depsOf(deps);
  if (req.method !== 'GET') return sendJson(res, 405, { error: 'method_not_allowed' });
  const site = req.headers['sec-fetch-site'];
  if (site && site !== 'same-origin' && site !== 'same-site') {
    return sendJson(res, 403, { error: 'forbidden' });
  }
  // M3: rate limit IP sebelum getUser, supaya banjir cek sesi tidak
  // mengamplifikasi panggilan ke Auth upstream.
  if (rateLimited('session-ip:' + clientIp(req), SESSION_MAX_PER_IP,
                  SESSION_WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
  }
  const cfg = readEnv(env);
  if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
  const token = sessionToken(req);
  if (!token) return sendJson(res, 200, { authenticated: false });
  const { user, rejected } = await getUser(cfg, token, fetchImpl);
  if (!user) {
    // Gangguan upstream: 503, cookie dipertahankan (sesi mungkin masih sah).
    if (!rejected) return sendJson(res, 503, { error: 'unavailable' });
    return sendJson(res, 200, { authenticated: false },
      { 'Set-Cookie': sessionCookie('', 0) });
  }
  return sendJson(res, 200, { authenticated: true });
}

function makePairHandler(action) {
  return async function handlePair(req, res, deps) {
    const { fetch: fetchImpl, env, now } = depsOf(deps);
    if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
    if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
    // M3: rate limit IP SEBELUM getUser. Sebelumnya penyerang tanpa login
    // bisa membanjiri info/approve dan tiap permintaan tetap memicu
    // panggilan getUser ke Auth upstream (amplifikasi + kuota).
    if (rateLimited('pair-ip:' + clientIp(req), PAIR_MAX_PER_IP, PAIR_WINDOW_MS, now)) {
      return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
    }
    const cfg = readEnv(env);
    if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
    const token = sessionToken(req);
    if (!token) return sendJson(res, 401, { error: 'login_required' });
    const { user, rejected } = await getUser(cfg, token, fetchImpl);
    if (!user) {
      // Gangguan upstream: 503, cookie dipertahankan. Penolakan tegas
      // 401/403: sesi mati, cookie dihapus.
      if (!rejected) return sendJson(res, 503, { error: 'unavailable' });
      return sendJson(res, 401, { error: 'login_required' },
        { 'Set-Cookie': sessionCookie('', 0) });
    }
    if (rateLimited('pair-user:' + user.id, PAIR_MAX_PER_USER, PAIR_WINDOW_MS, now)) {
      return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '300' });
    }
    const body = await readBody(req);
    const code = normalizeCode(body && body.code);
    // Satu-satunya error pairing: format salah, kode salah, kedaluwarsa, dan
    // sudah dipakai semuanya status + body yang sama persis.
    if (!code) return sendJson(res, 400, { error: 'pairing_failed' });
    const upstream = await upstreamJson(fetchImpl, cfg.base + '/functions/v1/pair-tv', {
      method: 'POST',
      headers: {
        apikey: cfg.key,
        Authorization: 'Bearer ' + token,
        'Content-Type': 'application/json',
      },
      // Dibangun ulang: hanya action + code. Identitas diambil pair-tv dari
      // JWT; field lain dari browser tidak diteruskan.
      body: JSON.stringify({ action, code }),
    });
    if (!upstream.ok || !upstream.data || upstream.data.ok !== true) {
      return sendJson(res, 400, { error: 'pairing_failed' });
    }
    if (action === 'info') {
      // Hanya nama perangkat yang boleh sampai ke browser.
      return sendJson(res, 200, {
        ok: true,
        deviceName: sanitizeDeviceName(upstream.data.deviceName),
      });
    }
    return sendJson(res, 200, { ok: true });
  };
}

module.exports = {
  handleLogin,
  handleLogout,
  handleSession,
  handleInfo: makePairHandler('info'),
  handleApprove: makePairHandler('approve'),
  _resetRate: () => rateBuckets.clear(),
  _readEnv: readEnv,
  _normalizeCode: normalizeCode,
  _rateLimited: rateLimited,
  _rateBucketCount: () => rateBuckets.size,
  _sanitizeDeviceName: sanitizeDeviceName,
};
