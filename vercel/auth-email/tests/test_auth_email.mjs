// Uji perilaku server route auth email (node stdlib saja, tanpa jaringan).
// Jalankan: node tests/test_auth_email.mjs  (dari root paket vercel/auth-email)
import assert from 'node:assert';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const lib = require('../api/auth/_lib.js');

const ENV = {
  NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue1234567',
};
const TOKEN = 'aaa.bbb.ccc';
const TOKEN_HASH = 'a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6';
const PASSWORD = 'kata-sandi-baru-123';

function mockRes() {
  return {
    statusCode: 0, headers: {}, body: '',
    setHeader(k, v) { this.headers[k.toLowerCase()] = v; },
    end(b) { this.body = b || ''; },
    json() { return JSON.parse(this.body); },
  };
}
function mockReq({ method = 'POST', headers = {}, body = {} } = {}) {
  return {
    method,
    headers: Object.assign({
      host: 'hutatsu.vercel.app',
      origin: 'https://hutatsu.vercel.app',
      'content-type': 'application/json',
      'x-forwarded-for': '203.0.113.7',
    }, headers),
    body,
    socket: { remoteAddress: '203.0.113.7' },
    on() {},
  };
}
function jsonRes(ok, status, data) {
  return { ok, status, json: async () => data };
}
// Fetch palsu serbaguna: catat panggilan, jawab per akhiran URL.
function fakeFetch(responders, calls) {
  return async (url, options) => {
    calls.push({ url, options });
    for (const [suffix, responder] of Object.entries(responders)) {
      if (url.includes(suffix)) {
        return typeof responder === 'function'
          ? responder(options, url) : responder;
      }
    }
    throw new Error('unexpected url ' + url);
  };
}
const verifyOk = () => jsonRes(true, 200, {
  access_token: TOKEN, refresh_token: 'refresh-should-not-leak',
  expires_in: 3600, user: { id: 'user-1' },
});

// Clock/sleep palsu: padding lantai mail tidak memperlambat probe lama.
const fast = { clock: () => 0, sleep: async () => {} };
let passed = 0;
async function check(name, fn) {
  lib._resetRate();
  await fn();
  passed += 1;
  console.log('ok -', name);
}

await check('forgot: generik sama ada/tidak ada akun + upstream gagal', async () => {
  const bodies = [];
  for (const responder of [
    () => jsonRes(true, 200, {}),
    () => jsonRes(false, 422, { msg: 'user not found' }),
    () => jsonRes(false, 500, { msg: 'smtp down' }),
    () => { throw new Error('network'); },
  ]) {
    const calls = [];
    const res = mockRes();
    await lib.handleForgot(
      mockReq({ body: { email: 'a@example.com' } }), res,
      { ...fast, fetch: fakeFetch({ '/auth/v1/recover': responder }, calls), env: ENV });
    assert.equal(res.statusCode, 200);
    bodies.push(res.body);
    assert.equal(calls.length, 1);
    assert.deepEqual(JSON.parse(calls[0].options.body),
      { email: 'a@example.com' });
    assert.equal(res.headers['cache-control'], 'no-store');
    assert.equal(res.headers['referrer-policy'], 'no-referrer');
    assert.ok(res.headers['content-security-policy']
      .includes("frame-ancestors 'none'"));
  }
  assert.ok(bodies.every((b) => b === bodies[0]), 'body generik identik');
  // Bentuk email tidak valid: generik sama, nol upstream.
  const calls = [];
  const res = mockRes();
  await lib.handleForgot(mockReq({ body: { email: 'bukan-email' } }), res,
    { ...fast, fetch: fakeFetch({}, calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.equal(res.body, bodies[0]);
  assert.equal(calls.length, 0);
});

await check('resend: type signup, generik, field browser lain dibuang', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleResend(
    mockReq({ body: { email: 'a@example.com', user_id: 'korban', next: 'https://evil.example' } }),
    res, { ...fast, fetch: fakeFetch({ '/auth/v1/resend': () => jsonRes(true, 200, {}) }, calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(calls[0].options.body),
    { type: 'signup', email: 'a@example.com' });
});

await check('forgot+resend: rate limit per email bersama + per IP', async () => {
  const fetchImpl = fakeFetch({
    '/auth/v1/recover': () => jsonRes(true, 200, {}),
    '/auth/v1/resend': () => jsonRes(true, 200, {}),
  }, []);
  let last;
  for (let i = 0; i < 6; i += 1) {
    last = mockRes();
    const handler = i % 2 ? lib.handleResend : lib.handleForgot;
    await handler(mockReq({ body: { email: 'Bomb@Example.com' } }), last,
      { ...fast, fetch: fetchImpl, env: ENV, now: 1000000 + i });
  }
  assert.equal(last.statusCode, 429);
  assert.equal(last.json().error, 'too_many_attempts');
  // IP: 20 permintaan email berbeda lolos, ke-21 kena.
  lib._resetRate();
  for (let i = 0; i < 21; i += 1) {
    last = mockRes();
    await lib.handleForgot(
      mockReq({ body: { email: 'user' + i + '@example.com' } }), last,
      { ...fast, fetch: fetchImpl, env: ENV, now: 2000000 + i });
  }
  assert.equal(last.statusCode, 429);
});

await check('captcha seam: sitekey terpasang tanpa token = 400 fail-closed', async () => {
  const env = Object.assign({}, ENV,
    { NEXT_PUBLIC_TURNSTILE_SITE_KEY: 'sitekey-test-123' });
  const calls = [];
  const res = mockRes();
  await lib.handleForgot(mockReq({ body: { email: 'a@example.com' } }), res,
    { ...fast, fetch: fakeFetch({ '/auth/v1/recover': () => jsonRes(true, 200, {}) }, calls), env });
  assert.equal(res.statusCode, 400);
  assert.equal(res.json().error, 'captcha_required');
  assert.equal(calls.length, 0, 'tanpa token tidak boleh ke upstream');
  // Dengan token: diteruskan ke Auth.
  const res2 = mockRes();
  await lib.handleForgot(
    mockReq({ body: { email: 'a@example.com', captchaToken: 'tok-captcha' } }),
    res2, { ...fast, fetch: fakeFetch({ '/auth/v1/recover': () => jsonRes(true, 200, {}) }, calls), env });
  assert.equal(res2.statusCode, 200);
  assert.deepEqual(JSON.parse(calls[0].options.body), {
    email: 'a@example.com',
    gotrue_meta_security: { captcha_token: 'tok-captcha' },
  });
});

await check('confirm GET tidak memverifikasi (anti-prefetch)', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleConfirm(
    mockReq({ method: 'GET', body: { token_hash: TOKEN_HASH, type: 'recovery' } }),
    res, { ...fast, fetch: fakeFetch({ '/auth/v1/verify': verifyOk }, calls), env: ENV });
  assert.equal(res.statusCode, 405);
  assert.equal(calls.length, 0);
});

await check('confirm recovery: cookie httpOnly 15 menit, tujuan tetap, next jahat diabaikan', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleConfirm(
    mockReq({ body: {
      token_hash: TOKEN_HASH, type: 'recovery',
      next: 'https://evil.example/phish', redirect: '//evil.example',
    } }),
    res, { ...fast, fetch: fakeFetch({ '/auth/v1/verify': verifyOk }, calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.equal(res.json().redirect, '/auth/update-password/');
  assert.ok(!res.body.includes(TOKEN) && !res.body.includes('refresh'));
  const cookie = res.headers['set-cookie'];
  assert.ok(cookie.startsWith('__Host-hutatsu_recovery='));
  assert.ok(cookie.includes('HttpOnly') && cookie.includes('Secure') &&
            cookie.includes('SameSite=Lax') && cookie.includes('Path=/'));
  assert.ok(cookie.includes('Max-Age=900'), 'umur pendek maks 15 menit');
  assert.deepEqual(JSON.parse(calls[0].options.body),
    { type: 'recovery', token_hash: TOKEN_HASH });
});

await check('confirm email: logout local, nol cookie, tujuan confirmed', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleConfirm(
    mockReq({ body: { token_hash: TOKEN_HASH, type: 'email', lang: 'en' } }),
    res, { ...fast, fetch: fakeFetch({
      '/auth/v1/verify': verifyOk,
      '/auth/v1/logout': () => jsonRes(true, 204, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.equal(res.json().redirect, '/auth/confirmed/en/');
  assert.equal(res.headers['set-cookie'], undefined);
  assert.ok(!res.body.includes(TOKEN));
  assert.ok(calls.some((c) => c.url.includes('/auth/v1/logout?scope=local')));
});

await check('confirm error generik identik: salah/kedaluwarsa/dipakai/type/format/pkce', async () => {
  const bodies = [];
  const cases = [
    { body: { token_hash: TOKEN_HASH, type: 'recovery' },
      fetch: { '/auth/v1/verify': () => jsonRes(false, 403, { msg: 'otp_expired' }) } },
    { body: { token_hash: TOKEN_HASH, type: 'email' },
      fetch: { '/auth/v1/verify': () => jsonRes(false, 401, { msg: 'invalid' }) } },
    { body: { token_hash: TOKEN_HASH, type: 'magiclink' }, fetch: {} },
    { body: { token_hash: TOKEN_HASH, type: 'signup' }, fetch: {} },
    { body: { token_hash: 'pendek', type: 'recovery' }, fetch: {} },
    { body: { token_hash: 'pkce_' + TOKEN_HASH, type: 'recovery' }, fetch: {} },
    { body: { token_hash: TOKEN_HASH + '!', type: 'recovery' }, fetch: {} },
    { body: { token_hash: TOKEN_HASH, type: 'recovery' },
      fetch: { '/auth/v1/verify': () => jsonRes(false, 500, {}) } },
  ];
  for (const c of cases) {
    lib._resetRate();
    const calls = [];
    const res = mockRes();
    await lib.handleConfirm(mockReq({ body: c.body }), res,
      { ...fast, fetch: fakeFetch(c.fetch, calls), env: ENV });
    assert.equal(res.statusCode, 400, JSON.stringify(c.body));
    if (!c.fetch['/auth/v1/verify']) {
      assert.equal(calls.length, 0,
        'type/format luar allowlist nol upstream: ' + JSON.stringify(c.body));
    }
    assert.equal(res.headers['set-cookie'], undefined);
    bodies.push(res.body);
  }
  assert.ok(bodies.every((b) => b === bodies[0]), 'error identik persis');
});

await check('update password: getUser dulu, PUT, others, local, cookie dihapus', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({
      headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
      body: { password: PASSWORD },
    }),
    res, { ...fast, fetch: fakeFetch({
      '/auth/v1/user': (options) => options.method === 'PUT'
        ? jsonRes(true, 200, { id: 'user-1' })
        : jsonRes(true, 200, { id: 'user-1' }),
      '/auth/v1/logout': () => jsonRes(true, 204, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.equal(res.json().sessions_revoked, true);
  assert.equal(res.json().redirect, '/auth/reset-complete/');
  assert.ok(!res.body.includes(PASSWORD) && !res.body.includes(TOKEN));
  assert.ok(res.headers['set-cookie'].includes('Max-Age=0'));
  const sequence = calls.map((c) => c.options.method + ' ' +
    c.url.replace('https://exampleproj.supabase.co', ''));
  assert.deepEqual(sequence, [
    'GET /auth/v1/user',
    'PUT /auth/v1/user',
    'POST /auth/v1/logout?scope=others',
    'POST /auth/v1/logout?scope=local',
  ]);
  assert.deepEqual(JSON.parse(calls[1].options.body), { password: PASSWORD });
});

await check('update: others gagal -> fallback global -> local', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({
      headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
      body: { password: PASSWORD, lang: 'en' },
    }),
    res, { ...fast, fetch: fakeFetch({
      '/auth/v1/user': (options) => options.method === 'PUT'
        ? jsonRes(true, 200, { id: 'user-1' })
        : jsonRes(true, 200, { id: 'user-1' }),
      'scope=others': () => jsonRes(false, 500, {}),
      '/auth/v1/logout': () => jsonRes(true, 204, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.equal(res.json().sessions_revoked, true,
    'fallback global sukses = tercabut');
  assert.equal(res.json().redirect, '/auth/reset-complete/en/');
  const scopes = calls.filter((c) => c.url.includes('logout'))
    .map((c) => c.url.split('scope=')[1]);
  assert.deepEqual(scopes, ['others', 'global', 'local']);
});

await check('update: tanpa cookie / getUser ditolak / gangguan / password pendek', async () => {
  // Tanpa cookie: 401, nol upstream.
  let calls = [];
  let res = mockRes();
  await lib.handleUpdatePassword(mockReq({ body: { password: PASSWORD } }), res,
    { ...fast, fetch: fakeFetch({}, calls), env: ENV });
  assert.equal(res.statusCode, 401);
  assert.equal(calls.length, 0);
  // getUser ditolak tegas: 401 + cookie dihapus, PUT tidak jalan.
  calls = []; res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({ headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
              body: { password: PASSWORD } }),
    res, { ...fast, fetch: fakeFetch({
      '/auth/v1/user': () => jsonRes(false, 401, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 401);
  assert.ok(res.headers['set-cookie'].includes('Max-Age=0'));
  assert.equal(calls.length, 1);
  // Gangguan upstream: 503, cookie dipertahankan.
  calls = []; res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({ headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
              body: { password: PASSWORD } }),
    res, { ...fast, fetch: fakeFetch({
      '/auth/v1/user': () => jsonRes(false, 503, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 503);
  assert.equal(res.headers['set-cookie'], undefined);
  // Password < 8: 400 sesudah getUser, PUT tidak jalan.
  calls = []; res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({ headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
              body: { password: 'pendek' } }),
    res, { ...fast, fetch: fakeFetch({
      '/auth/v1/user': () => jsonRes(true, 200, { id: 'user-1' }),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 400);
  assert.equal(res.json().error, 'password_rejected');
  assert.equal(calls.length, 1);
});

await check('env fail-closed: hilang/salah bentuk/secret key = 503', async () => {
  for (const env of [
    {},
    { NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co' },
    { NEXT_PUBLIC_SUPABASE_URL: 'http://exampleproj.supabase.co',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue1234567' },
    { NEXT_PUBLIC_SUPABASE_URL: 'https://evil.example',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue1234567' },
    { NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_' + 'secret_' + 'testvalue1234567789' },
    Object.assign({}, ENV, { NEXT_PUBLIC_TURNSTILE_SITE_KEY: '!!' }),
  ]) {
    const calls = [];
    const res = mockRes();
    await lib.handleForgot(mockReq({ body: { email: 'a@example.com' } }), res,
      { ...fast, fetch: fakeFetch({}, calls), env });
    assert.equal(res.statusCode, 503, JSON.stringify(Object.keys(env)));
    assert.equal(res.json().error, 'unavailable');
    assert.equal(calls.length, 0);
  }
});

await check('origin/CSRF + method + content-type + body cap', async () => {
  const fetchImpl = fakeFetch({
    '/auth/v1/recover': () => jsonRes(true, 200, {}),
  }, []);
  for (const headers of [{ origin: undefined },
                         { origin: 'https://evil.example' },
                         { 'sec-fetch-site': 'cross-site' }]) {
    const res = mockRes();
    await lib.handleForgot(mockReq({ headers, body: { email: 'a@example.com' } }),
      res, { ...fast, fetch: fetchImpl, env: ENV });
    assert.equal(res.statusCode, 403, JSON.stringify(headers));
  }
  let res = mockRes();
  await lib.handleForgot(mockReq({ method: 'GET', body: {} }), res,
    { ...fast, fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 405);
  res = mockRes();
  await lib.handleForgot(
    mockReq({ headers: { 'content-type': 'text/plain' },
              body: { email: 'a@example.com' } }),
    res, { ...fast, fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 400);
  res = mockRes();
  await lib.handleConfirm(
    mockReq({ body: { token_hash: 'a'.repeat(5000), type: 'recovery' } }),
    res, { ...fast, fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 413);
  res = mockRes();
  await lib.handleForgot(
    mockReq({ headers: { 'content-length': '99999' },
              body: { email: 'a@example.com' } }),
    res, { ...fast, fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 413);
});

await check('confirm rate limit per IP', async () => {
  const fetchImpl = fakeFetch({
    '/auth/v1/verify': () => jsonRes(false, 403, {}),
  }, []);
  let last;
  for (let i = 0; i < 31; i += 1) {
    last = mockRes();
    await lib.handleConfirm(
      mockReq({ body: { token_hash: TOKEN_HASH, type: 'recovery' } }), last,
      { ...fast, fetch: fetchImpl, env: ENV, now: 3000000 + i });
  }
  assert.equal(last.statusCode, 429);
});

await check('M1 padding lantai: instan/lambat/format-invalid/captcha sama >=750ms', async () => {
  async function timed(handler, body, env, upstreamDelayMs) {
    lib._resetRate();
    let t = 1000;
    const sleeps = [];
    const calls = [];
    const fetchImpl = async (url, options) => {
      calls.push({ url, options });
      t += upstreamDelayMs; // upstream lambat menggerakkan clock palsu
      return jsonRes(true, 200, {});
    };
    const res = mockRes();
    const start = t;
    await handler(mockReq({ body }), res, {
      fetch: fetchImpl, env, now: start,
      clock: () => t,
      sleep: async (ms) => { sleeps.push(ms); t += ms; },
    });
    return { res, elapsed: t - start, sleeps, calls };
  }
  const instant = await timed(lib.handleForgot, { email: 'a@example.com' }, ENV, 0);
  const slow = await timed(lib.handleForgot, { email: 'a@example.com' }, ENV, 2000);
  const invalid = await timed(lib.handleForgot, { email: 'bukan-email' }, ENV, 0);
  const resendInstant = await timed(lib.handleResend, { email: 'a@example.com' }, ENV, 0);
  const captchaEnv = Object.assign({}, ENV,
    { NEXT_PUBLIC_TURNSTILE_SITE_KEY: 'sitekey-test-123' });
  const captcha = await timed(lib.handleForgot, { email: 'a@example.com' },
    captchaEnv, 0);
  for (const r of [instant, slow, invalid, resendInstant, captcha]) {
    assert.ok(r.elapsed >= 750, 'lantai 750ms: ' + r.elapsed);
  }
  assert.equal(instant.res.statusCode, 200);
  assert.equal(slow.res.statusCode, 200);
  assert.equal(instant.res.body, slow.res.body, 'status/body identik');
  assert.equal(invalid.res.body, instant.res.body);
  assert.equal(invalid.calls.length, 0);
  assert.equal(captcha.res.statusCode, 400);
  assert.equal(captcha.res.json().error, 'captcha_required');
  assert.equal(captcha.calls.length, 0);
  assert.ok(instant.sleeps.length >= 1 && slow.sleeps.length === 0,
    'instan dipadding, lambat di atas lantai tidak ditambah');
});

await check('M2 captcha sebelum bucket email: 5x tanpa token, bertoken tidak 429', async () => {
  const env = Object.assign({}, ENV,
    { NEXT_PUBLIC_TURNSTILE_SITE_KEY: 'sitekey-test-123' });
  const calls = [];
  const fetchImpl = fakeFetch({
    '/auth/v1/recover': () => jsonRes(true, 200, {}),
  }, calls);
  for (let i = 0; i < 5; i += 1) {
    const res = mockRes();
    await lib.handleForgot(mockReq({ body: { email: 'korban@example.com' } }),
      res, { ...fast, fetch: fetchImpl, env, now: 4000000 + i });
    assert.equal(res.statusCode, 400);
    assert.equal(res.json().error, 'captcha_required');
  }
  const res = mockRes();
  await lib.handleForgot(
    mockReq({ body: { email: 'korban@example.com', captchaToken: 'tok' } }),
    res, { ...fast, fetch: fetchImpl, env, now: 4000010 });
  assert.equal(res.statusCode, 200, 'bucket email tidak terbakar tanpa token');
  assert.equal(calls.length, 1);
});

await check('M3 revoke parsial: others+global gagal = sessions_revoked:false', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({
      headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
      body: { password: PASSWORD },
    }),
    res, { ...fast, fetch: fakeFetch({
      '/auth/v1/user': (options) => options.method === 'PUT'
        ? jsonRes(true, 200, { id: 'user-1' })
        : jsonRes(true, 200, { id: 'user-1' }),
      'scope=others': () => jsonRes(false, 500, {}),
      'scope=global': () => jsonRes(false, 503, {}),
      '/auth/v1/logout': () => jsonRes(true, 204, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 200, 'kata sandi sudah berubah');
  assert.equal(res.json().ok, true);
  assert.equal(res.json().sessions_revoked, false);
  assert.ok(res.headers['set-cookie'].includes('Max-Age=0'));
  const scopes = calls.filter((c) => c.url.includes('logout'))
    .map((c) => c.url.split('scope=')[1]);
  assert.deepEqual(scopes, ['others', 'global', 'local']);
});

await check('M4 type luar allowlist nol upstream eksplisit', async () => {
  for (const type of ['magiclink', 'signup', 'email_change', 'invite',
                      'recovery ', 'RECOVERY', '']) {
    lib._resetRate();
    const calls = [];
    const res = mockRes();
    await lib.handleConfirm(
      mockReq({ body: { token_hash: TOKEN_HASH, type } }), res,
      { ...fast, fetch: fakeFetch({ '/auth/v1/verify': verifyOk }, calls),
        env: ENV });
    assert.equal(res.statusCode, 400, type);
    assert.equal(calls.length, 0, 'nol upstream untuk type ' + type);
  }
});

await check('L1 stream oversize: 413 bersih pause/drain tanpa destroy', async () => {
  const handlers = {};
  let paused = 0; let resumed = 0; let destroyed = 0;
  const req = {
    method: 'POST',
    headers: {
      host: 'hutatsu.vercel.app',
      origin: 'https://hutatsu.vercel.app',
      'content-type': 'application/json',
      'x-forwarded-for': '203.0.113.7',
    },
    socket: { remoteAddress: '203.0.113.7' },
    on(ev, fn) { handlers[ev] = fn; },
    pause() { paused += 1; },
    resume() { resumed += 1; },
    destroy() { destroyed += 1; },
  };
  const calls = [];
  const res = mockRes();
  const pending = lib.handleConfirm(req, res,
    { ...fast, fetch: fakeFetch({}, calls), env: ENV });
  handlers.data(Buffer.alloc(3000, 97));
  handlers.data(Buffer.alloc(3000, 97)); // melewati cap 4096
  handlers.data(Buffer.alloc(3000, 97)); // sisa stream di-drain dibuang
  handlers.end();
  await pending;
  assert.equal(res.statusCode, 413);
  assert.equal(res.json().error, 'too_large');
  assert.equal(destroyed, 0, 'socket tidak di-destroy');
  assert.ok(paused >= 1 && resumed >= 1, 'pause lalu drain');
  assert.equal(calls.length, 0);
});

await check('LOW: content-type persis, origin path, env port/charset, env update dulu', async () => {
  const fetchImpl = fakeFetch({
    '/auth/v1/recover': () => jsonRes(true, 200, {}),
  }, []);
  let res = mockRes();
  await lib.handleForgot(
    mockReq({ headers: { 'content-type': 'application/jsonx' },
              body: { email: 'a@example.com' } }),
    res, { ...fast, fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 400, 'application/jsonx ditolak');
  lib._resetRate();
  res = mockRes();
  await lib.handleForgot(
    mockReq({ headers: { 'content-type': 'application/json; charset=utf-8' },
              body: { email: 'a@example.com' } }),
    res, { ...fast, fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 200, 'parameter charset sah');
  for (const origin of ['https://hutatsu.vercel.app/path',
                        'https://hutatsu.vercel.app/?x=1',
                        'https://hutatsu.vercel.app/#frag']) {
    lib._resetRate();
    res = mockRes();
    await lib.handleForgot(
      mockReq({ headers: { origin }, body: { email: 'a@example.com' } }),
      res, { ...fast, fetch: fetchImpl, env: ENV });
    assert.equal(res.statusCode, 403, origin);
  }
  for (const env of [
    { NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co:8443',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue1234567' },
    { NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_test!value1234567' },
    { NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_pendek' },
  ]) {
    lib._resetRate();
    res = mockRes();
    await lib.handleForgot(mockReq({ body: { email: 'a@example.com' } }), res,
      { ...fast, fetch: fetchImpl, env });
    assert.equal(res.statusCode, 503, JSON.stringify(env));
  }
  // Env update sebelum rate limit: 21x env rusak tetap 503, bukan 429.
  lib._resetRate();
  for (let i = 0; i < 21; i += 1) {
    res = mockRes();
    await lib.handleUpdatePassword(
      mockReq({ headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
                body: { password: PASSWORD } }),
      res, { ...fast, fetch: fetchImpl, env: {}, now: 5000000 + i });
    assert.equal(res.statusCode, 503, 'iterasi ' + i);
  }
});

console.log('PROBE OK ' + passed + '/' + passed);
