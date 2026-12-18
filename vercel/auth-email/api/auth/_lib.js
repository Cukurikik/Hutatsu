'use strict';
/*
 * Hutatsu Vercel V2 — server route reset password + konfirmasi email
 * (paket merge-aman, nol dependensi, REST Supabase Auth langsung).
 *
 * Prinsip:
 * - Alur token_hash + verifyOtp server-side (POST /auth/v1/verify), BUKAN
 *   PKCE code (terikat browser peminta) dan BUKAN implicit fragment.
 *   Reset diminta dari aplikasi, email dibuka di browser lain: token_hash
 *   bekerja lintas perangkat.
 * - Anti-prefetch scanner email: halaman confirm statis, GET tidak pernah
 *   memverifikasi apa pun. Verifikasi hanya POST same-origin eksplisit dari
 *   tombol interstitial. Route ini menolak method selain POST.
 * - Type allowlist ketat: hanya 'recovery' dan 'email'. Tujuan sesudah
 *   verifikasi dipetakan tetap per type (+ bahasa allowlist id/en);
 *   parameter next/redirect dari URL/body tidak dibaca sama sekali.
 * - Error token salah/kedaluwarsa/sudah dipakai/type salah/format salah =
 *   status + body generik yang sama persis.
 * - Form forgot/resend menjawab generik yang sama ada/tidak ada akun
 *   (anti-enumerasi), termasuk bila upstream gagal: membedakan kegagalan
 *   kirim hanya untuk akun nyata adalah oracle keberadaan akun. Wording UI
 *   kondisional ("jika email terdaftar...") supaya tetap jujur. Semua
 *   jalur generik (termasuk format email tidak valid dan captcha-required)
 *   dipadding ke lantai waktu respons yang sama supaya waktu upstream
 *   instan vs lambat tidak menjadi timing oracle; sisa risiko bila SMTP
 *   upstream lebih lambat dari lantai dicatat di README.
 * - Sesi recovery: access token hanya cookie __Host- httpOnly, maks
 *   15 menit; refresh token tidak disimpan dan tidak pernah ke JS browser.
 *   Update password memvalidasi getUser() server-side sebelum PUT user,
 *   lalu mencabut sesi lain (scope=others, fallback scope=global bila
 *   others gagal) dan sign-out lokal (scope=local) + hapus cookie. Bila
 *   others DAN global gagal, respons jujur sessions_revoked:false (kata
 *   sandi tetap berubah, UI memperingatkan tanpa mengklaim tercabut).
 *   Konfirmasi email tidak meninggalkan sesi web: logout scope=local
 *   segera, cookie tidak pernah dipasang.
 * - Env hanya nama publik Supabase URL/publishable (+ sitekey captcha
 *   publik opsional). Env hilang/salah bentuk/secret key = fail-closed
 *   503. Tujuan redirect relatif tetap, jadi site URL env tidak
 *   dibutuhkan dan Host/forwarded-host tidak dipercaya untuk redirect.
 * - Captcha seam: bila NEXT_PUBLIC_TURNSTILE_SITE_KEY terpasang, token
 *   captcha wajib ada di body dan diteruskan ke Auth
 *   (gotrue_meta_security.captcha_token); tanpa token = 400 fail-closed,
 *   captcha tidak pernah dilemahkan/dilewati diam-diam. Widget-nya sendiri
 *   belum dipasang (skrip pihak ketiga di rute auth dilarang paket ini);
 *   lihat README gerbang captcha sebelum live.
 * - Nol log buatan sendiri: token, email, password tidak dicatat. Bucket
 *   rate limit per email memakai hash SHA-256, bukan email mentah.
 */
const crypto = require('node:crypto');

const COOKIE_NAME = '__Host-hutatsu_recovery';
const JWT_RE = /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
// token_hash Supabase: charset ketat + cap. Prefix pkce_ ditolak eksplisit:
// itu token alur PKCE, bukan alur email token_hash paket ini.
const TOKEN_HASH_RE = /^[A-Za-z0-9_-]{20,200}$/;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const CAPTCHA_SITEKEY_RE = /^[A-Za-z0-9_-]{10,128}$/;
const MAIL_BODY_MAX = 8192; // menampung token captcha
const SMALL_BODY_MAX = 4096;
const UPSTREAM_TIMEOUT_MS = 8000;
const RECOVERY_COOKIE_MAX_AGE = 900; // 15 menit
const PASSWORD_MIN = 8; // samakan aplikasi (auth_screens: length < 8 ditolak)
const PASSWORD_MAX = 256;
const MAIL_MIN_RESPONSE_MS = 750; // lantai padding anti timing-oracle mail

// Tujuan tetap per type + bahasa. Tidak ada masukan URL yang masuk peta ini.
const DESTINATIONS = {
  recovery: { id: '/auth/update-password/', en: '/auth/update-password/en/' },
  email: { id: '/auth/confirmed/', en: '/auth/confirmed/en/' },
  resetDone: { id: '/auth/reset-complete/', en: '/auth/reset-complete/en/' },
};

// Rate limit. In-memory per instance function (lapisan pertama; WAF/Upstash
// saat merge bila trafik menuntut, lihat README). Forgot+resend berbagi
// bucket yang sama supaya keduanya tidak bisa digabung untuk email bombing.
const MAIL_IP_WINDOW_MS = 15 * 60 * 1000;
const MAIL_MAX_PER_IP = 20;
const MAIL_EMAIL_WINDOW_MS = 60 * 60 * 1000;
const MAIL_MAX_PER_EMAIL = 5;
const CONFIRM_WINDOW_MS = 15 * 60 * 1000;
const CONFIRM_MAX_PER_IP = 30;
const UPDATE_WINDOW_MS = 15 * 60 * 1000;
const UPDATE_MAX_PER_IP = 20;
const RATE_BUCKET_MAX = 10000;
const rateBuckets = new Map();

// Eviction: buang bucket kedaluwarsa dulu, lalu tertua satu per satu.
// JANGAN clear-all: itu mereset semua hitungan sekaligus (pola V3 L2).
function evictRateBuckets(now) {
  if (rateBuckets.size <= RATE_BUCKET_MAX) return;
  for (const [key, hits] of rateBuckets) {
    if (rateBuckets.size <= RATE_BUCKET_MAX) break;
    if (!hits.length || now - hits[hits.length - 1] >= MAIL_EMAIL_WINDOW_MS) {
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
  if (parsed.port) return null; // port eksplisit ditolak fail-closed
  if (!/^[a-z0-9-]+\.supabase\.co$/.test(parsed.hostname)) return null;
  if (parsed.pathname !== '/' && parsed.pathname !== '') return null;
  if (parsed.search || parsed.hash || parsed.username || parsed.password) return null;
  // Hanya publishable key. Secret/service key ditolak fail-closed.
  if (!/^sb_publishable_[A-Za-z0-9_-]{16,}$/.test(key)) return null;
  // Sitekey captcha publik opsional; salah bentuk = fail-closed juga,
  // jangan diam-diam menganggap captcha tidak dikonfigurasi.
  const sitekey = (env && env.NEXT_PUBLIC_TURNSTILE_SITE_KEY) || '';
  if (sitekey && !CAPTCHA_SITEKEY_RE.test(sitekey)) return null;
  return { base: parsed.origin, key, captchaRequired: Boolean(sitekey) };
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

// Asumsi header platform sama dengan V3: x-forwarded-for/x-real-ip hanya
// dipercaya di belakang edge Vercel. Di luar Vercel header ini bisa
// dipalsukan dan rate limit per IP bisa dilewati — lihat README.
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
  // Origin sah hanya scheme://host[:port]; path/query/fragment/userinfo
  // berarti header bukan Origin browser yang wajar -> tolak.
  if ((parsed.pathname !== '/' && parsed.pathname !== '') ||
      parsed.search || parsed.hash || parsed.username || parsed.password) {
    return false;
  }
  if (parsed.protocol === 'https:') return true;
  // http hanya untuk pengembangan lokal.
  return parsed.protocol === 'http:' &&
    (parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1');
}

// Body JSON ketat: content-type wajib application/json, cap byte keras.
// Hasil: { value } | { invalid: true } | { tooLarge: true }.
function readBody(req, maxBytes) {
  return new Promise((resolve) => {
    const type = String(req.headers['content-type'] || '');
    if (!/^application\/json(;.*)?$/i.test(type.trim())) {
      return resolve({ invalid: true });
    }
    const declared = Number(req.headers['content-length']);
    if (Number.isFinite(declared) && declared > maxBytes) {
      return resolve({ tooLarge: true });
    }
    if (req.body && typeof req.body === 'object') {
      // Body sudah diparse platform; cap tetap ditegakkan atas bentuk JSON.
      if (JSON.stringify(req.body).length > maxBytes) {
        return resolve({ tooLarge: true });
      }
      return resolve({ value: req.body });
    }
    if (typeof req.body === 'string') {
      if (Buffer.byteLength(req.body) > maxBytes) return resolve({ tooLarge: true });
      try { return resolve({ value: JSON.parse(req.body) }); }
      catch (_) { return resolve({ invalid: true }); }
    }
    let size = 0;
    const chunks = [];
    let settled = false;
    const done = (result) => { if (!settled) { settled = true; resolve(result); } };
    let oversize = false;
    req.on('data', (chunk) => {
      if (oversize) return; // drain: buang sisa stream, jangan destroy
      size += chunk.length;
      if (size > maxBytes) {
        oversize = true;
        chunks.length = 0;
        // Pause lalu resume untuk drain sisa body supaya respons 413
        // terkirim bersih di koneksi yang sama; memutus socket
        // paksa dan bisa membuat klien melihat error jaringan, bukan 413.
        if (typeof req.pause === 'function') req.pause();
        done({ tooLarge: true });
        if (typeof req.resume === 'function') req.resume();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (oversize) return;
      try { done({ value: JSON.parse(Buffer.concat(chunks).toString('utf8')) }); }
      catch (_) { done({ invalid: true }); }
    });
    req.on('error', () => done({ invalid: true }));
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

function authHeaders(cfg, token) {
  const headers = { apikey: cfg.key, 'Content-Type': 'application/json' };
  if (token) headers.Authorization = 'Bearer ' + token;
  return headers;
}

// Validasi getUser server-side (pola V3 M3): penolakan tegas 401/403
// dibedakan dari gangguan upstream 5xx/network/respons cacat. Gangguan
// menjawab 503 dan cookie TIDAK dihapus; sesi mungkin masih sah.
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

function langOf(body) {
  return body && body.lang === 'en' ? 'en' : 'id';
}

function depsOf(deps) {
  const clock = (deps && deps.clock) || Date.now;
  return {
    fetch: (deps && deps.fetch) || globalThis.fetch,
    env: (deps && deps.env) || process.env,
    now: deps && typeof deps.now === 'number' ? deps.now : clock(),
    clock,
    sleep: (deps && deps.sleep) ||
      ((ms) => new Promise((resolve) => setTimeout(resolve, ms))),
  };
}

// Forgot password (POST /auth/v1/recover) + kirim ulang konfirmasi signup
// (POST /auth/v1/resend type=signup). Respons selalu generik yang sama.
function makeMailHandler(action) {
  return async function handleMail(req, res, deps) {
    const { fetch: fetchImpl, env, now, clock, sleep } = depsOf(deps);
    const startedAt = clock();
    // Padding lantai: jalur generik tidak boleh menjawab lebih cepat dari
    // MAIL_MIN_RESPONSE_MS, apa pun jalur internalnya (format tidak valid,
    // captcha-required, upstream instan/lambat). clock/sleep injectable
    // untuk probe; produksi memakai Date.now/setTimeout.
    const sendPadded = async (status, body, extraHeaders) => {
      const remaining = MAIL_MIN_RESPONSE_MS - (clock() - startedAt);
      if (remaining > 0) await sleep(remaining);
      return sendJson(res, status, body, extraHeaders);
    };
    if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
    if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
    const cfg = readEnv(env);
    if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
    if (rateLimited('mail-ip:' + clientIp(req), MAIL_MAX_PER_IP,
                    MAIL_IP_WINDOW_MS, now)) {
      return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '900' });
    }
    const parsed = await readBody(req, MAIL_BODY_MAX);
    if (parsed.tooLarge) return sendJson(res, 413, { error: 'too_large' });
    if (parsed.invalid || !parsed.value || typeof parsed.value !== 'object') {
      return sendJson(res, 400, { error: 'bad_request' });
    }
    const body = parsed.value;
    const email = typeof body.email === 'string' ? body.email.trim() : '';
    // Bentuk email tidak valid: jawab generik yang sama tanpa upstream.
    // Akun dengan bentuk itu tidak mungkin ada; membedakan jawabannya
    // hanya memberi oracle dan membocorkan validasi server.
    if (!email || email.length > 254 || !EMAIL_RE.test(email)) {
      return sendPadded(200, { ok: true });
    }
    // Captcha dicek SEBELUM rate limit per email: permintaan tanpa token
    // tidak boleh membakar bucket email korban (5x tanpa token lalu
    // permintaan bertoken sah tidak boleh kena 429).
    const captchaToken = typeof body.captchaToken === 'string'
      ? body.captchaToken : '';
    if (captchaToken.length > 4096) {
      return sendPadded(400, { error: 'bad_request' });
    }
    // Seam captcha fail-closed: sitekey terpasang = token wajib. Jangan
    // pernah meneruskan permintaan tanpa token berharap Auth meloloskan.
    if (cfg.captchaRequired && !captchaToken) {
      return sendPadded(400, { error: 'captcha_required' });
    }
    const emailKey = crypto.createHash('sha256')
      .update(email.toLowerCase()).digest('hex');
    if (rateLimited('mail-email:' + emailKey, MAIL_MAX_PER_EMAIL,
                    MAIL_EMAIL_WINDOW_MS, now)) {
      return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '3600' });
    }
    // Body upstream dibangun ulang; field browser lain tidak diteruskan.
    // redirect_to sengaja tidak dikirim: tautan email dibangun template
    // dari SiteURL + token_hash, bukan dari parameter permintaan ini.
    const upstreamBody = action === 'resend'
      ? { type: 'signup', email }
      : { email };
    if (captchaToken) {
      upstreamBody.gotrue_meta_security = { captcha_token: captchaToken };
    }
    await upstreamJson(
      fetchImpl,
      cfg.base + (action === 'resend' ? '/auth/v1/resend' : '/auth/v1/recover'),
      { method: 'POST', headers: authHeaders(cfg), body: JSON.stringify(upstreamBody) });
    // Hasil upstream sengaja tidak dibedakan: akun ada/tidak ada, batas
    // kirim Auth, dan kegagalan SMTP semuanya jawaban generik yang sama,
    // dipadding ke lantai yang sama dengan jalur generik lain.
    return sendPadded(200, { ok: true });
  };
}

// Verifikasi token_hash. Hanya POST eksplisit dari interstitial; GET ke
// route ini 405 dan tidak menyentuh upstream sama sekali.
async function handleConfirm(req, res, deps) {
  const { fetch: fetchImpl, env, now } = depsOf(deps);
  if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
  if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
  const cfg = readEnv(env);
  if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
  if (rateLimited('confirm-ip:' + clientIp(req), CONFIRM_MAX_PER_IP,
                  CONFIRM_WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '900' });
  }
  const parsed = await readBody(req, SMALL_BODY_MAX);
  if (parsed.tooLarge) return sendJson(res, 413, { error: 'too_large' });
  if (parsed.invalid || !parsed.value || typeof parsed.value !== 'object') {
    return sendJson(res, 400, { error: 'bad_request' });
  }
  const body = parsed.value;
  const type = body.type;
  const tokenHash = typeof body.token_hash === 'string' ? body.token_hash : '';
  // Satu-satunya error konfirmasi: type di luar allowlist, format token
  // salah, token salah/kedaluwarsa/sudah dipakai, dan gangguan upstream
  // semuanya status + body yang sama persis. Parameter next/redirect di
  // body tidak dibaca; tujuan hanya dari peta tetap DESTINATIONS.
  if ((type !== 'recovery' && type !== 'email') ||
      !TOKEN_HASH_RE.test(tokenHash) || tokenHash.startsWith('pkce_')) {
    return sendJson(res, 400, { error: 'confirm_failed' });
  }
  const upstream = await upstreamJson(fetchImpl, cfg.base + '/auth/v1/verify', {
    method: 'POST',
    headers: authHeaders(cfg),
    body: JSON.stringify({ type, token_hash: tokenHash }),
  });
  const token = upstream.data && upstream.data.access_token;
  if (!upstream.ok || typeof token !== 'string' || !JWT_RE.test(token) ||
      !upstream.data.user || typeof upstream.data.user.id !== 'string') {
    return sendJson(res, 400, { error: 'confirm_failed' });
  }
  const lang = langOf(body);
  if (type === 'email') {
    // Konfirmasi email tidak meninggalkan sesi web: cabut sesi hasil
    // verify sekarang juga (scope=local), cookie tidak pernah dipasang,
    // refresh token dibuang. Kegagalan logout tidak mengubah hasil:
    // token tidak disimpan di mana pun sesudah respons ini.
    await upstreamJson(fetchImpl, cfg.base + '/auth/v1/logout?scope=local', {
      method: 'POST',
      headers: authHeaders(cfg, token),
    });
    return sendJson(res, 200, { ok: true, redirect: DESTINATIONS.email[lang] });
  }
  // Recovery: access token hanya cookie httpOnly umur pendek. Refresh
  // token sengaja tidak disimpan; sesudah 15 menit minta link baru.
  let maxAge = Number(upstream.data.expires_in) || RECOVERY_COOKIE_MAX_AGE;
  maxAge = Math.max(60, Math.min(RECOVERY_COOKIE_MAX_AGE, Math.floor(maxAge)));
  return sendJson(res, 200,
    { ok: true, redirect: DESTINATIONS.recovery[lang] },
    { 'Set-Cookie': sessionCookie(token, maxAge) });
}

// Update password dengan sesi recovery dari cookie.
async function handleUpdatePassword(req, res, deps) {
  const { fetch: fetchImpl, env, now } = depsOf(deps);
  if (req.method !== 'POST') return sendJson(res, 405, { error: 'method_not_allowed' });
  if (!originOk(req)) return sendJson(res, 403, { error: 'forbidden' });
  // Env divalidasi sebelum rate limit (sama seperti mail/confirm):
  // konfigurasi rusak menjawab 503 fail-closed, bukan 429 yang menutupi.
  const cfg = readEnv(env);
  if (!cfg) return sendJson(res, 503, { error: 'unavailable' });
  if (rateLimited('update-ip:' + clientIp(req), UPDATE_MAX_PER_IP,
                  UPDATE_WINDOW_MS, now)) {
    return sendJson(res, 429, { error: 'too_many_attempts' }, { 'Retry-After': '900' });
  }
  const token = sessionToken(req);
  if (!token) return sendJson(res, 401, { error: 'session_expired' });
  // getUser server-side sebelum password disentuh: isi cookie tidak
  // dipercaya begitu saja.
  const { user, rejected } = await getUser(cfg, token, fetchImpl);
  if (!user) {
    if (!rejected) return sendJson(res, 503, { error: 'unavailable' });
    return sendJson(res, 401, { error: 'session_expired' },
      { 'Set-Cookie': sessionCookie('', 0) });
  }
  const parsed = await readBody(req, SMALL_BODY_MAX);
  if (parsed.tooLarge) return sendJson(res, 413, { error: 'too_large' });
  if (parsed.invalid || !parsed.value || typeof parsed.value !== 'object') {
    return sendJson(res, 400, { error: 'bad_request' });
  }
  const password = typeof parsed.value.password === 'string'
    ? parsed.value.password : '';
  if (password.length < PASSWORD_MIN || password.length > PASSWORD_MAX) {
    return sendJson(res, 400, { error: 'password_rejected' });
  }
  const updated = await upstreamJson(fetchImpl, cfg.base + '/auth/v1/user', {
    method: 'PUT',
    headers: authHeaders(cfg, token),
    body: JSON.stringify({ password }),
  });
  if (!updated.ok) {
    // Gangguan upstream bukan password lemah: 503 jujur, cookie tetap.
    if (updated.status === 0 || updated.status >= 500) {
      return sendJson(res, 503, { error: 'unavailable' });
    }
    return sendJson(res, 400, { error: 'password_rejected' });
  }
  // Password berubah: cabut sesi lain supaya perangkat lama wajib login
  // ulang. scope=others mencabut semua sesi kecuali sesi recovery ini;
  // bila others gagal, fallback fail-safe scope=global (termasuk sesi
  // ini — memang akan dibuang juga). Terakhir sign-out lokal best-effort
  // dan cookie selalu dihapus. Password tidak pernah masuk respons/log.
  const others = await upstreamJson(
    fetchImpl, cfg.base + '/auth/v1/logout?scope=others', {
      method: 'POST',
      headers: authHeaders(cfg, token),
    });
  let sessionsRevoked = others.ok;
  if (!others.ok) {
    const global = await upstreamJson(
      fetchImpl, cfg.base + '/auth/v1/logout?scope=global', {
        method: 'POST',
        headers: authHeaders(cfg, token),
      });
    sessionsRevoked = global.ok;
  }
  await upstreamJson(fetchImpl, cfg.base + '/auth/v1/logout?scope=local', {
    method: 'POST',
    headers: authHeaders(cfg, token),
  });
  // Kata sandi sudah berubah apa pun hasil revoke, jadi tetap 200; tetapi
  // bila others DAN global gagal, sessions_revoked:false supaya UI
  // memperingatkan jujur dan tidak mengklaim sesi lain tercabut.
  return sendJson(res, 200,
    { ok: true, sessions_revoked: sessionsRevoked,
      redirect: DESTINATIONS.resetDone[langOf(parsed.value)] },
    { 'Set-Cookie': sessionCookie('', 0) });
}

module.exports = {
  handleForgot: makeMailHandler('forgot'),
  handleResend: makeMailHandler('resend'),
  handleConfirm,
  handleUpdatePassword,
  _resetRate: () => rateBuckets.clear(),
  _readEnv: readEnv,
  _destinations: DESTINATIONS,
  _rateBucketCount: () => rateBuckets.size,
};
