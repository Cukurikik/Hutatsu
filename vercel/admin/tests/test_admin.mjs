// Probe perilaku server panel admin V5 C1 (node stdlib, fetch palsu).
import assert from 'node:assert';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const lib = require('../api/admin/_lib.js');

const ADMIN_ID = '11111111-2222-3333-4444-555555555555';
const OTHER_ID = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const FACTOR_ID = '99999999-8888-7777-6666-555555555555';
const ENV = {
  NEXT_PUBLIC_SUPABASE_URL: 'https://hutatsutest.supabase.co',
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_testkey123456',
  SUPABASE_SECRET_KEY: 'sb_secret_testkey123456789',
};

function jwt(claims) {
  const enc = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  return enc({ alg: 'HS256' }) + '.' + enc(claims) + '.signaturepart';
}
const nowSec = Math.floor(Date.now() / 1000);
const tokenAal2 = jwt({ sub: ADMIN_ID, aal: 'aal2', exp: nowSec + 1800 });
const tokenAal1 = jwt({ sub: ADMIN_ID, aal: 'aal1', exp: nowSec + 1800 });
const tokenOther = jwt({ sub: OTHER_ID, aal: 'aal2', exp: nowSec + 1800 });

function mockRes() {
  return {
    statusCode: 0, headers: {}, body: '',
    setHeader(k, v) { this.headers[k.toLowerCase()] = v; },
    end(b) { this.body = b || ''; },
    json() { return JSON.parse(this.body); },
  };
}
function req({ method = 'GET', url = '/api/admin/overview', cookie, body, origin } = {}) {
  const headers = { host: 'hutatsu.vercel.app', 'user-agent': 'probe-agent/1.0' };
  if (cookie) headers.cookie = '__Host-hutatsu_admin=' + cookie;
  if (origin) headers.origin = origin;
  if (body !== undefined) headers['content-type'] = 'application/json';
  return { method, url, headers, body, socket: { remoteAddress: '203.0.113.7' } };
}

// Upstream palsu mencatat semua panggilan untuk asersi urutan/secret.
function fakeFetch({ allowlist = [ADMIN_ID], auditOk = true, userFactors = true } = {}) {
  const calls = [];
  const fetchImpl = async (url, options = {}) => {
    const u = new URL(url);
    const auth = (options.headers && options.headers.Authorization) || '';
    calls.push({ path: u.pathname + u.search, method: options.method || 'GET', auth, body: options.body || null });
    const reply = (status, data, headers) => ({
      ok: status >= 200 && status < 300, status,
      json: async () => data,
      headers: { get: (n) => (headers && headers[n.toLowerCase()]) || null },
    });
    if (u.pathname === '/auth/v1/user') {
      const sub = auth.includes(tokenOther) ? OTHER_ID : ADMIN_ID;
      if (!auth.startsWith('Bearer ') || auth.length < 20) return reply(401, {});
      return reply(200, {
        id: sub, email: 'owner@example.com',
        factors: userFactors
          ? [{ id: FACTOR_ID, factor_type: 'totp', status: 'verified' }] : [],
      });
    }
    if (u.pathname === '/rest/v1/admin_users' && (options.method || 'GET') === 'GET'
        && !auth.includes('sb_secret_')) {
      const sub = auth.includes(tokenOther) ? OTHER_ID : ADMIN_ID;
      return reply(200, allowlist.includes(sub) ? [{ user_id: sub }] : []);
    }
    if (u.pathname === '/rest/v1/admin_audit_log' && options.method === 'POST') {
      return auditOk ? reply(201, null) : reply(500, {});
    }
    if (options.headers && options.headers.Prefer === 'count=exact') {
      return reply(200, [], { 'content-range': '0-0/7' });
    }
    if (u.pathname === '/auth/v1/admin/users') {
      return reply(200, { users: [{
        id: OTHER_ID, email: 'pengguna@example.co.id',
        created_at: '2026-12-01T00:00:00Z', last_sign_in_at: null,
        email_confirmed_at: '2026-12-01T00:00:00Z',
        user_metadata: { nama: 'rahasia-metadata' },
      }] });
    }
    if (u.pathname === '/rest/v1/profiles') {
      return reply(200, [{ id: OTHER_ID, display_name: 'Budi Santoso', created_at: '2026-12-01T00:00:00Z' }]);
    }
    if (u.pathname === '/rest/v1/tv_pairings') {
      return reply(200, [{
        id: OTHER_ID, status: 'pending', device_name: 'TV Ruang',
        app_user_id: OTHER_ID, created_at: '2026-12-01T00:00:00Z', expires_at: 123,
      }]);
    }
    if (u.pathname === '/rest/v1/admin_audit_log') {
      return reply(200, [{
        id: 1, actor_user_id: ADMIN_ID, action: 'denied', target_type: 'allowlist',
        result: 'denied', ip_hash: 'abcdef0123456789abcdef', user_agent: 'probe',
        created_at: '2026-12-01T00:00:00Z',
      }]);
    }
    if (u.pathname === '/auth/v1/token') {
      return reply(200, { access_token: tokenAal1, expires_in: 3600, refresh_token: 'refresh-rahasia' });
    }
    if (u.pathname.endsWith('/challenge')) return reply(200, { id: FACTOR_ID });
    if (u.pathname.endsWith('/verify')) {
      const parsed = JSON.parse(options.body);
      if (parsed.code !== '123456') return reply(422, {});
      return reply(200, { access_token: tokenAal2, expires_in: 3600 });
    }
    if (u.pathname === '/auth/v1/logout') return reply(204, null);
    return reply(404, {});
  };
  return { fetchImpl, calls };
}

let passed = 0;
async function check(name, fn) {
  lib._resetRate();
  await fn();
  passed += 1;
  console.log('ok -', name);
}

await check('env: secret absen (Preview) fail-closed 503, nol upstream', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  const env = { ...ENV };
  delete env.SUPABASE_SECRET_KEY;
  await lib.handleOverview(req({ cookie: tokenAal2 }), res, { fetch: fetchImpl, env });
  assert.equal(res.statusCode, 503);
  assert.equal(calls.length, 0);
});

await check('env: secret di nama publik / publishable salah bentuk ditolak', async () => {
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_SECRET_KEY: 'sb_secret_x123456789' }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_x123456789' }), null);
  assert.equal(lib._readEnv({ ...ENV, SUPABASE_SECRET_KEY: 'eyJlegacyservice' }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_URL: 'https://hutatsutest.supabase.co:8443' }), null);
  assert.ok(lib._readEnv(ENV));
});

await check('tanpa cookie: 401, secret tidak disentuh', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  await lib.handleOverview(req({}), res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 401);
  assert.ok(!calls.some((c) => c.auth.includes('sb_secret_')));
});

await check('aal1 ditolak 403 + audit denied, data tidak dibaca', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  await lib.handleUsers(req({ url: '/api/admin/users', cookie: tokenAal1 }), res,
    { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 403);
  const audit = calls.find((c) => c.path.startsWith('/rest/v1/admin_audit_log') && c.method === 'POST');
  assert.ok(audit, 'audit denied wajib');
  const payload = JSON.parse(audit.body);
  assert.equal(payload.action, 'denied');
  assert.equal(payload.target_type, 'mfa');
  assert.equal(payload.actor_user_id, ADMIN_ID);
  assert.ok(!JSON.stringify(payload).includes('203.0.113.7'), 'IP mentah terlarang');
  assert.match(payload.ip_hash, /^[0-9a-f]{64}$/);
  assert.ok(!calls.some((c) => c.path.startsWith('/auth/v1/admin/users')),
    'data user tidak boleh dibaca untuk aal1');
  assert.ok(!calls.some((c) => c.path.startsWith('/rest/v1/admin_users')),
    'aal1 berhenti sebelum allowlist');
});

await check('non-admin aal2 ditolak allowlist JWT sendiri + audit denied', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  await lib.handleOverview(req({ cookie: tokenOther }), res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 403);
  const allow = calls.find((c) => c.path.startsWith('/rest/v1/admin_users'));
  assert.ok(allow.auth.includes(tokenOther), 'allowlist memakai JWT user');
  assert.ok(!allow.auth.includes('sb_secret_'));
  const secretCalls = calls.filter((c) => c.auth.includes('sb_secret_'));
  assert.ok(secretCalls.every((c) => c.method === 'POST'
    && c.path.startsWith('/rest/v1/admin_audit_log')),
    'secret hanya untuk audit denied, bukan baca data');
});

await check('admin aal2: overview agregat + audit sebelum data', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  await lib.handleOverview(req({ cookie: tokenAal2 }), res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 200);
  const body = res.json();
  assert.equal(body.profiles, 7);
  assert.equal(body.pairings.pending, 7);
  const auditAt = calls.findIndex((c) => c.method === 'POST'
    && c.path.startsWith('/rest/v1/admin_audit_log'));
  const dataAt = calls.findIndex((c) => c.auth.includes('sb_secret_') && c.method === 'GET');
  assert.ok(auditAt >= 0 && auditAt < dataAt, 'audit mendahului baca data');
  assert.equal(res.headers['cache-control'], 'no-store');
  assert.equal(res.headers['referrer-policy'], 'no-referrer');
  assert.ok(res.headers['content-security-policy'].includes("frame-ancestors 'none'"));
});

await check('users termasking: email/UUID/nama, metadata tidak bocor', async () => {
  const { fetchImpl } = fakeFetch();
  const res = mockRes();
  await lib.handleUsers(req({ url: '/api/admin/users', cookie: tokenAal2 }), res,
    { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 200);
  const text = res.body;
  assert.ok(!text.includes('pengguna@example.co.id'));
  assert.ok(!text.includes('Budi Santoso'));
  assert.ok(!text.includes('rahasia-metadata'));
  assert.ok(!text.includes(OTHER_ID));
  const body = res.json();
  assert.equal(body.users[0].email, 'p***@e***.id');
  assert.equal(body.profiles[0].display_name, 'B***');
});

await check('pairings: query kolom eksplisit tanpa secret, app_user termasking', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  await lib.handlePairings(req({ url: '/api/admin/pairings', cookie: tokenAal2 }), res,
    { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 200);
  const query = calls.find((c) => c.path.startsWith('/rest/v1/tv_pairings') && c.method === 'GET');
  assert.ok(query.path.includes('select=id,status,device_name,app_user_id,created_at,expires_at'));
  for (const bad of ['tv_secret', 'app_secret', 'tracker_blob', 'code']) {
    assert.ok(!query.path.includes(bad), 'kolom terlarang di query: ' + bad);
  }
  assert.ok(!res.body.includes(OTHER_ID));
});

await check('audit gagal: data tidak diberikan (503)', async () => {
  const { fetchImpl, calls } = fakeFetch({ auditOk: false });
  const res = mockRes();
  await lib.handleOverview(req({ cookie: tokenAal2 }), res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 503);
  assert.ok(!calls.some((c) => c.auth.includes('sb_secret_') && c.method === 'GET'));
});

await check('login: cookie __Host- httpOnly maks 1 jam, token/refresh tak ke body', async () => {
  const { fetchImpl } = fakeFetch();
  const res = mockRes();
  await lib.handleLogin(req({
    method: 'POST', url: '/api/admin/login',
    origin: 'https://hutatsu.vercel.app',
    body: { email: 'owner@example.com', password: 'password-uji' },
  }), res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 200);
  const cookie = res.headers['set-cookie'];
  assert.ok(cookie.startsWith('__Host-hutatsu_admin='));
  assert.ok(cookie.includes('HttpOnly; Secure; SameSite=Lax'));
  assert.ok(cookie.includes('Max-Age=3600'));
  assert.ok(!res.body.includes(tokenAal1));
  assert.ok(!res.body.includes('refresh-rahasia'));
  assert.equal(res.json().mfa_required, true);
});

await check('login tanpa Origin same-host ditolak 403', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  await lib.handleLogin(req({
    method: 'POST', url: '/api/admin/login',
    origin: 'https://jahat.example',
    body: { email: 'owner@example.com', password: 'x' },
  }), res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 403);
  assert.equal(calls.length, 0);
});

await check('MFA: kode benar menukar cookie ke aal2, kode salah 403 + audit', async () => {
  const ok = fakeFetch();
  const resOk = mockRes();
  await lib.handleMfa(req({
    method: 'POST', url: '/api/admin/mfa', cookie: tokenAal1,
    origin: 'https://hutatsu.vercel.app', body: { code: '123456' },
  }), resOk, { fetch: ok.fetchImpl, env: ENV });
  assert.equal(resOk.statusCode, 200);
  assert.ok(resOk.headers['set-cookie'].includes(tokenAal2));
  assert.ok(!resOk.body.includes(tokenAal2));

  lib._resetRate();
  const bad = fakeFetch();
  const resBad = mockRes();
  await lib.handleMfa(req({
    method: 'POST', url: '/api/admin/mfa', cookie: tokenAal1,
    origin: 'https://hutatsu.vercel.app', body: { code: '000000' },
  }), resBad, { fetch: bad.fetchImpl, env: ENV });
  assert.equal(resBad.statusCode, 403);
  assert.ok(bad.calls.some((c) => c.method === 'POST'
    && c.path.startsWith('/rest/v1/admin_audit_log')));
});

await check('session stage: login/mfa/denied/ready tanpa data', async () => {
  const stages = [
    [undefined, 'login'], [tokenAal1, 'mfa'],
    [tokenOther, 'denied'], [tokenAal2, 'ready'],
  ];
  for (const [cookie, stage] of stages) {
    lib._resetRate();
    const { fetchImpl } = fakeFetch();
    const res = mockRes();
    await lib.handleSession(req({ url: '/api/admin/session', cookie }), res,
      { fetch: fetchImpl, env: ENV });
    assert.equal(res.statusCode, 200);
    assert.equal(res.json().stage, stage);
  }
});

await check('masking unit + rate limit data IP sebelum upstream', async () => {
  assert.equal(lib._maskEmail('a@b.co'), 'a***@b***.co');
  assert.equal(lib._maskEmail('bukan-email'), '***');
  assert.equal(lib._maskUuid(ADMIN_ID), '11111111…5555');
  const { fetchImpl, calls } = fakeFetch();
  let last;
  for (let i = 0; i < 61; i += 1) {
    last = mockRes();
    await lib.handleOverview(req({}), last, { fetch: fetchImpl, env: ENV });
  }
  assert.equal(last.statusCode, 429);
  assert.equal(calls.length, 0, 'tanpa cookie tidak ada upstream, termasuk saat 429');
});

console.log('PROBE OK', passed + '/' + passed);
