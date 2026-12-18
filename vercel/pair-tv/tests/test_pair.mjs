// Uji perilaku server route pairing (node stdlib saja, tanpa jaringan).
// Jalankan: node tests/test_pair.mjs  (dari root paket vercel/pair-tv)
import assert from 'node:assert';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const lib = require('../api/pair/_lib.js');

const ENV = {
  NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue123456',
};
const TOKEN = 'aaa.bbb.ccc';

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
// Fetch palsu: getUser selalu user-1; pair-tv diatur per kasus.
function fakeFetch(pairResponder, calls) {
  return async (url, options) => {
    calls.push({ url, options });
    if (url.endsWith('/auth/v1/user')) return jsonRes(true, 200, { id: 'user-1' });
    if (url.endsWith('/functions/v1/pair-tv')) return pairResponder(options);
    if (url.includes('/auth/v1/token')) {
      return jsonRes(true, 200, {
        access_token: TOKEN, refresh_token: 'refresh-should-not-leak', expires_in: 3600,
      });
    }
    if (url.endsWith('/auth/v1/logout')) return jsonRes(true, 204, {});
    throw new Error('unexpected url ' + url);
  };
}
const authed = { cookie: '__Host-hutatsu_pair=' + TOKEN };

let passed = 0;
async function check(name, fn) {
  lib._resetRate();
  await fn();
  passed += 1;
  console.log('ok -', name);
}

await check('login: cookie httpOnly, token tidak di body', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleLogin(
    mockReq({ body: { email: 'a@example.com', password: 'secret-pw' } }),
    res, { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.ok(!res.body.includes(TOKEN) && !res.body.includes('refresh'));
  const cookie = res.headers['set-cookie'];
  assert.ok(cookie.includes('HttpOnly') && cookie.includes('Secure') &&
            cookie.includes('SameSite=Lax') && cookie.startsWith('__Host-'));
  assert.equal(res.headers['cache-control'], 'no-store');
  assert.equal(res.headers['referrer-policy'], 'no-referrer');
  assert.ok(res.headers['content-security-policy'].includes("frame-ancestors 'none'"));
});

await check('origin hilang / lintas situs ditolak 403', async () => {
  for (const headers of [{ origin: undefined }, { origin: 'https://evil.example' },
                         { 'sec-fetch-site': 'cross-site' }]) {
    const res = mockRes();
    await lib.handleApprove(mockReq({ headers: Object.assign({}, authed, headers),
      body: { code: 'ABCD2345' } }),
      res, { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), []), env: ENV });
    assert.equal(res.statusCode, 403, JSON.stringify(headers));
  }
});

await check('info: hanya deviceName diteruskan, secret upstream dibuang', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleInfo(mockReq({ headers: authed, body: { code: 'abcd2345', user_id: 'victim' } }),
    res, {
      fetch: fakeFetch(() => jsonRes(true, 200, {
        ok: true, deviceName: 'TV Ruang Tamu',
        appSecret: 'LEAK', tv_secret: 'LEAK2', trackerBlob: 'LEAK3',
      }), calls),
      env: ENV,
    });
  assert.equal(res.statusCode, 200);
  assert.deepEqual(res.json(), { ok: true, deviceName: 'TV Ruang Tamu' });
  assert.ok(!res.body.includes('LEAK'));
  // getUser dipanggil sebelum pair-tv; body upstream persis action+code,
  // user_id dari browser diabaikan; JWT user diteruskan.
  assert.ok(calls[0].url.endsWith('/auth/v1/user'));
  const upstreamBody = JSON.parse(calls[1].options.body);
  assert.deepEqual(upstreamBody, { action: 'info', code: 'ABCD2345' });
  assert.equal(calls[1].options.headers.Authorization, 'Bearer ' + TOKEN);
});

await check('error generik sama: salah/kedaluwarsa/dipakai/format', async () => {
  const cases = [
    () => jsonRes(false, 404, { error: 'not_found' }),
    () => jsonRes(false, 410, { error: 'expired' }),
    () => jsonRes(false, 409, { error: 'already_used' }),
    () => jsonRes(true, 200, { ok: false, error: 'expired' }),
  ];
  const seen = new Set();
  for (const responder of cases) {
    const res = mockRes();
    await lib.handleApprove(mockReq({ headers: authed, body: { code: 'ABCD2345' } }),
      res, { fetch: fakeFetch(responder, []), env: ENV });
    seen.add(res.statusCode + ' ' + res.body);
  }
  const badFormat = mockRes();
  await lib.handleApprove(mockReq({ headers: authed, body: { code: 'IO01' } }),
    badFormat, { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), []), env: ENV });
  seen.add(badFormat.statusCode + ' ' + badFormat.body);
  assert.equal(seen.size, 1, [...seen].join(' | '));
  assert.ok([...seen][0].startsWith('400'));
});

await check('tanpa login 401; getUser gagal 401', async () => {
  const res = mockRes();
  await lib.handleApprove(mockReq({ body: { code: 'ABCD2345' } }), res,
    { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), []), env: ENV });
  assert.equal(res.statusCode, 401);
  const res2 = mockRes();
  await lib.handleApprove(mockReq({ headers: authed, body: { code: 'ABCD2345' } }), res2, {
    fetch: async () => jsonRes(false, 401, {}), env: ENV,
  });
  assert.equal(res2.statusCode, 401);
});

await check('env belum terpasang / secret key = fail-closed 503', async () => {
  for (const env of [{}, {
    NEXT_PUBLIC_SUPABASE_URL: 'https://exampleproj.supabase.co',
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_shouldneverbehere123',
  }, {
    NEXT_PUBLIC_SUPABASE_URL: 'https://evil.example',
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testvalue123456',
  }]) {
    const res = mockRes();
    await lib.handleInfo(mockReq({ headers: authed, body: { code: 'ABCD2345' } }), res,
      { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), []), env });
    assert.equal(res.statusCode, 503);
    assert.deepEqual(res.json(), { error: 'unavailable' });
  }
});

await check('rate limit per user: percobaan ke-11 kena 429', async () => {
  const fetchImpl = fakeFetch(() => jsonRes(false, 404, { error: 'not_found' }), []);
  let last;
  for (let i = 0; i < 11; i += 1) {
    last = mockRes();
    await lib.handleInfo(mockReq({ headers: authed, body: { code: 'ABCD2345' } }),
      last, { fetch: fetchImpl, env: ENV, now: 1000000 });
  }
  assert.equal(last.statusCode, 429);
});

await check('approve sukses; session; logout membersihkan cookie', async () => {
  const res = mockRes();
  await lib.handleApprove(mockReq({ headers: authed, body: { code: 'ABCD2345' } }), res,
    { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true, appSecret: 'LEAK' }), []), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.deepEqual(res.json(), { ok: true });

  const ses = mockRes();
  await lib.handleSession(mockReq({ method: 'GET', headers: authed }), ses,
    { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), []), env: ENV });
  assert.deepEqual(ses.json(), { authenticated: true });

  const out = mockRes();
  await lib.handleLogout(mockReq({ headers: authed }), out,
    { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), []), env: ENV });
  assert.equal(out.statusCode, 200);
  assert.ok(out.headers['set-cookie'].includes('Max-Age=0'));
});

console.log('PROBE OK', passed);
