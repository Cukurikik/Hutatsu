// Uji perilaku server route pairing (node stdlib saja, tanpa jaringan).
// Jalankan: node tests/test_pair.mjs  (dari root paket vercel/pair-tv)
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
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
    if (url.includes('/auth/v1/logout')) return jsonRes(true, 204, {});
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
  assert.ok(res2.headers['set-cookie'].includes('Max-Age=0'),
    'penolakan tegas 401 membersihkan cookie');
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

await check('H1 logout scope=local, bukan global', async () => {
  const calls = [];
  const res = mockRes();
  await lib.handleLogout(mockReq({ headers: authed }), res,
    { fetch: fakeFetch(() => jsonRes(true, 200, { ok: true }), calls), env: ENV });
  assert.equal(res.statusCode, 200);
  assert.equal(calls.length, 1);
  assert.ok(calls[0].url.endsWith('/auth/v1/logout?scope=local'),
    'logout harus scope=local: ' + calls[0].url);
  assert.ok(!calls[0].url.includes('scope=global'));
  assert.ok(res.headers['set-cookie'].includes('Max-Age=0'));
});

await check('M3 gangguan getUser: 503 dan cookie TIDAK dihapus (info/session)', async () => {
  const gangguan = [
    async () => jsonRes(false, 500, {}),
    async () => jsonRes(false, 503, {}),
    async () => { throw new Error('network down'); },
    async () => jsonRes(true, 200, {}), // respons cacat tanpa id
  ];
  for (const fetchImpl of gangguan) {
    const res = mockRes();
    await lib.handleInfo(mockReq({ headers: authed, body: { code: 'ABCD2345' } }), res,
      { fetch: fetchImpl, env: ENV });
    assert.equal(res.statusCode, 503);
    assert.deepEqual(res.json(), { error: 'unavailable' });
    assert.equal(res.headers['set-cookie'], undefined,
      'cookie tidak boleh dihapus saat gangguan');
    const ses = mockRes();
    await lib.handleSession(mockReq({ method: 'GET', headers: authed }), ses,
      { fetch: fetchImpl, env: ENV });
    assert.equal(ses.statusCode, 503);
    assert.equal(ses.headers['set-cookie'], undefined);
  }
  // Bandingkan: penolakan tegas session 401 -> authenticated false + cookie bersih.
  const ses = mockRes();
  await lib.handleSession(mockReq({ method: 'GET', headers: authed }), ses,
    { fetch: async () => jsonRes(false, 401, {}), env: ENV });
  assert.equal(ses.statusCode, 200);
  assert.deepEqual(ses.json(), { authenticated: false });
  assert.ok(ses.headers['set-cookie'].includes('Max-Age=0'));
});

await check('M3 rate limit IP pair sebelum getUser', async () => {
  let getUserCalls = 0;
  const fetchImpl = async (url) => {
    if (url.endsWith('/auth/v1/user')) { getUserCalls += 1; return jsonRes(true, 200, { id: 'user-1' }); }
    return jsonRes(false, 404, {});
  };
  let last;
  for (let i = 0; i < 31; i += 1) {
    last = mockRes();
    await lib.handleInfo(mockReq({ headers: authed, body: { code: 'ABCD2345' } }),
      last, { fetch: fetchImpl, env: ENV, now: 2000000 });
  }
  assert.equal(last.statusCode, 429);
  assert.equal(getUserCalls, 30,
    'permintaan ke-31 (IP) ditolak sebelum getUser, bukan sesudahnya');
});

await check('M3 rate limit IP session sebelum getUser', async () => {
  let getUserCalls = 0;
  const fetchImpl = async () => { getUserCalls += 1; return jsonRes(true, 200, { id: 'user-1' }); };
  let last;
  for (let i = 0; i < 61; i += 1) {
    last = mockRes();
    await lib.handleSession(mockReq({ method: 'GET', headers: authed }),
      last, { fetch: fetchImpl, env: ENV, now: 3000000 });
  }
  assert.equal(last.statusCode, 429);
  assert.equal(getUserCalls, 60,
    'cek sesi ke-61 (IP) ditolak sebelum getUser');
});

await check('M3 login gangguan upstream 503, kredensial salah tetap 401', async () => {
  for (const [fetchImpl, want] of [
    [async () => jsonRes(false, 500, {}), 503],
    [async () => { throw new Error('down'); }, 503],
    [async () => jsonRes(false, 400, { error: 'invalid_grant' }), 401],
  ]) {
    const res = mockRes();
    await lib.handleLogin(
      mockReq({ body: { email: 'a@example.com', password: 'x' } }),
      res, { fetch: fetchImpl, env: ENV });
    assert.equal(res.statusCode, want);
    assert.equal(res.headers['set-cookie'], undefined);
  }
});

await check('L2 eviction buang tertua, bukan clear-all', async () => {
  const now = 4000000;
  for (let i = 0; i < 5000; i += 1) lib._rateLimited('k' + i, 100, 300000, now);
  assert.equal(lib._rateLimited('victim', 1, 300000, now), false);
  assert.equal(lib._rateLimited('victim', 1, 300000, now), true, 'victim kena limit');
  for (let i = 5000; i < 11000; i += 1) lib._rateLimited('k' + i, 100, 300000, now);
  assert.ok(lib._rateBucketCount() <= 10000, 'bucket dibatasi');
  assert.equal(lib._rateLimited('victim', 1, 300000, now), true,
    'hitungan victim tidak ikut ter-reset eviction (bukan clear-all)');
  assert.equal(lib._rateLimited('k0', 1, 300000, now), false,
    'bucket tertua k0 sudah terbuang');
});

await check('L3 deviceName: bidi/zero-width dibuang', async () => {
  const res = mockRes();
  await lib.handleInfo(mockReq({ headers: authed, body: { code: 'ABCD2345' } }), res, {
    fetch: fakeFetch(() => jsonRes(true, 200, {
      ok: true,
      deviceName: 'TV\u202Eevil\u200B\u2066Ruang\uFEFF Tamu\u0007\u061C',
    }), []),
    env: ENV,
  });
  assert.equal(res.statusCode, 200);
  assert.equal(res.json().deviceName, 'TVevilRuang Tamu');
  assert.equal(lib._sanitizeDeviceName('A\u200CB\u200DC\u2060D\u2028E\u00ADF'),
    'ABCDEF');
});

await check('L6 format kode UI konsisten server + valid flag v', async () => {
  for (const rel of ['../pair/index.html', '../pair/en/index.html']) {
    const html = readFileSync(new URL(rel, import.meta.url), 'utf8');
    const pattern = html.match(/pattern="([^"]+)"/)[1];
    // Browser mengompilasi atribut pattern HTML dengan flag v
    // (unicodeSets); pattern invalid diabaikan diam-diam, jadi
    // kompilasi di sini wajib flag v juga, bukan tanpa flag.
    const re = new RegExp('^(?:' + pattern + ')$', 'v');
    for (const good of ['ABCD2345', 'abcd2345', 'ABCD-2345', 'ABCD 2345',
                        'A B C D 2 3 4 5']) {
      assert.ok(re.test(good), rel + ' harus menerima ' + good);
      assert.equal(lib._normalizeCode(good), 'ABCD2345');
    }
    for (const bad of ['IO01ABCD', 'ABCDEFG', 'ABCD23456', 'ABCD234!', '']) {
      assert.ok(!re.test(bad), rel + ' harus menolak ' + JSON.stringify(bad));
      assert.equal(lib._normalizeCode(bad), null);
    }
  }
});

console.log('PROBE OK', passed);
