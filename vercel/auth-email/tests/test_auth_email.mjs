// Uji perilaku server route auth email (node stdlib saja, tanpa jaringan).
// Jalankan: node tests/test_auth_email.mjs  (dari root paket vercel/auth-email)
import assert from 'node:assert';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const lib = require('../api/auth/_lib.js');

const ENV = {
  NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue123456',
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
      { fetch: fakeFetch({ '/auth/v1/recover': responder }, calls), env: ENV });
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
    { fetch: fakeFetch({}, calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.equal(res.body, bodies[0]);
  assert.equal(calls.length, 0);
});

await check('resend: type signup, generik, field browser lain dibuang', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleResend(
    mockReq({ body: { email: 'a@example.com', user_id: 'korban', next: 'https://evil.example' } }),
    res, { fetch: fakeFetch({ '/auth/v1/resend': () => jsonRes(true, 200, {}) }, calls), env: ENV });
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
      { fetch: fetchImpl, env: ENV, now: 1000000 + i });
  }
  assert.equal(last.statusCode, 429);
  assert.equal(last.json().error, 'too_many_attempts');
  // IP: 20 permintaan email berbeda lolos, ke-21 kena.
  lib._resetRate();
  for (let i = 0; i < 21; i += 1) {
    last = mockRes();
    await lib.handleForgot(
      mockReq({ body: { email: 'user' + i + '@example.com' } }), last,
      { fetch: fetchImpl, env: ENV, now: 2000000 + i });
  }
  assert.equal(last.statusCode, 429);
});

await check('captcha seam: sitekey terpasang tanpa token = 400 fail-closed', async () => {
  const env = Object.assign({}, ENV,
    { NEXT_PUBLIC_TURNSTILE_SITE_KEY: 'sitekey-test-123' });
  const calls = [];
  const res = mockRes();
  await lib.handleForgot(mockReq({ body: { email: 'a@example.com' } }), res,
    { fetch: fakeFetch({ '/auth/v1/recover': () => jsonRes(true, 200, {}) }, calls), env });
  assert.equal(res.statusCode, 400);
  assert.equal(res.json().error, 'captcha_required');
  assert.equal(calls.length, 0, 'tanpa token tidak boleh ke upstream');
  // Dengan token: diteruskan ke Auth.
  const res2 = mockRes();
  await lib.handleForgot(
    mockReq({ body: { email: 'a@example.com', captchaToken: 'tok-captcha' } }),
    res2, { fetch: fakeFetch({ '/auth/v1/recover': () => jsonRes(true, 200, {}) }, calls), env });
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
    res, { fetch: fakeFetch({ '/auth/v1/verify': verifyOk }, calls), env: ENV });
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
    res, { fetch: fakeFetch({ '/auth/v1/verify': verifyOk }, calls), env: ENV });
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
    res, { fetch: fakeFetch({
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
      { fetch: fakeFetch(c.fetch, calls), env: ENV });
    assert.equal(res.statusCode, 400, JSON.stringify(c.body));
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
    res, { fetch: fakeFetch({
      '/auth/v1/user': (options) => options.method === 'PUT'
        ? jsonRes(true, 200, { id: 'user-1' })
        : jsonRes(true, 200, { id: 'user-1' }),
      '/auth/v1/logout': () => jsonRes(true, 204, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 200);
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
    res, { fetch: fakeFetch({
      '/auth/v1/user': (options) => options.method === 'PUT'
        ? jsonRes(true, 200, { id: 'user-1' })
        : jsonRes(true, 200, { id: 'user-1' }),
      'scope=others': () => jsonRes(false, 500, {}),
      '/auth/v1/logout': () => jsonRes(true, 204, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 200);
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
    { fetch: fakeFetch({}, calls), env: ENV });
  assert.equal(res.statusCode, 401);
  assert.equal(calls.length, 0);
  // getUser ditolak tegas: 401 + cookie dihapus, PUT tidak jalan.
  calls = []; res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({ headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
              body: { password: PASSWORD } }),
    res, { fetch: fakeFetch({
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
    res, { fetch: fakeFetch({
      '/auth/v1/user': () => jsonRes(false, 503, {}),
    }, calls), env: ENV });
  assert.equal(res.statusCode, 503);
  assert.equal(res.headers['set-cookie'], undefined);
  // Password < 8: 400 sesudah getUser, PUT tidak jalan.
  calls = []; res = mockRes();
  await lib.handleUpdatePassword(
    mockReq({ headers: { cookie: '__Host-hutatsu_recovery=' + TOKEN },
              body: { password: 'pendek' } }),
    res, { fetch: fakeFetch({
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
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue123456' },
    { NEXT_PUBLIC_SUPABASE_URL: 'https://evil.example',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue123456' },
    { NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_' + 'secret_' + 'testvalue123456789' },
    Object.assign({}, ENV, { NEXT_PUBLIC_TURNSTILE_SITE_KEY: '!!' }),
  ]) {
    const calls = [];
    const res = mockRes();
    await lib.handleForgot(mockReq({ body: { email: 'a@example.com' } }), res,
      { fetch: fakeFetch({}, calls), env });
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
      res, { fetch: fetchImpl, env: ENV });
    assert.equal(res.statusCode, 403, JSON.stringify(headers));
  }
  let res = mockRes();
  await lib.handleForgot(mockReq({ method: 'GET', body: {} }), res,
    { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 405);
  res = mockRes();
  await lib.handleForgot(
    mockReq({ headers: { 'content-type': 'text/plain' },
              body: { email: 'a@example.com' } }),
    res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 400);
  res = mockRes();
  await lib.handleConfirm(
    mockReq({ body: { token_hash: 'a'.repeat(5000), type: 'recovery' } }),
    res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 413);
  res = mockRes();
  await lib.handleForgot(
    mockReq({ headers: { 'content-length': '99999' },
              body: { email: 'a@example.com' } }),
    res, { fetch: fetchImpl, env: ENV });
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
      { fetch: fetchImpl, env: ENV, now: 3000000 + i });
  }
  assert.equal(last.statusCode, 429);
});

console.log('PROBE OK ' + passed + '/' + passed);
