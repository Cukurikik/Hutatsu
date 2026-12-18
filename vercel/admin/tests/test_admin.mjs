// Probe perilaku server panel admin V5 C1 (node stdlib, fetch palsu).
import assert from 'node:assert';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const lib = require('../api/admin/_lib.js');

const ADMIN_ID = '11111111-2222-3333-4444-555555555555';
const OTHER_ID = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const FACTOR_ID = '99999999-8888-7777-6666-555555555555';
const ENV = {
  VERCEL_ENV: 'production',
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
function req({ method = 'GET', url = '/api/admin/overview', cookie, body, origin, headers: extra } = {}) {
  const headers = { host: 'hutatsu.vercel.app', 'user-agent': 'probe-agent/1.0' };
  if (cookie) headers.cookie = '__Host-hutatsu_admin=' + cookie;
  if (origin) headers.origin = origin;
  if (body !== undefined) headers['content-type'] = 'application/json';
  if (extra) Object.assign(headers, extra);
  return { method, url, headers, body, socket: { remoteAddress: '203.0.113.7' } };
}

// Upstream palsu mencatat semua panggilan untuk asersi urutan/secret.
function fakeFetch({ allowlist = [ADMIN_ID], auditOk = true, userFactors = true, loginOk = true } = {}) {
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
      if (!loginOk) return reply(400, {});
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
  // M2: fail-closed kecuali production; flag probe hanya lokal/test.
  const noVercel = { ...ENV };
  delete noVercel.VERCEL_ENV;
  assert.equal(lib._readEnv(noVercel), null, 'tanpa VERCEL_ENV/flag mati');
  assert.ok(lib._readEnv({ ...noVercel, HUTATSU_ADMIN_ALLOW_NONPROD: '1' }),
    'probe lokal eksplisit hidup');
  assert.ok(lib._readEnv({ ...ENV, VERCEL_ENV: 'development', HUTATSU_ADMIN_ALLOW_NONPROD: '1' }));
  assert.ok(lib._readEnv({ ...ENV, VERCEL_ENV: 'test', HUTATSU_ADMIN_ALLOW_NONPROD: '1' }));
  assert.equal(lib._readEnv({ ...ENV, VERCEL_ENV: 'preview' }), null);
  assert.equal(lib._readEnv({ ...ENV, VERCEL_ENV: 'preview', HUTATSU_ADMIN_ALLOW_NONPROD: '1' }),
    null, 'flag probe tidak membuka Preview');
  assert.equal(lib._readEnv({ ...ENV, VERCEL_ENV: 'staging', HUTATSU_ADMIN_ALLOW_NONPROD: '1' }), null);
  assert.equal(lib._readEnv({ ...ENV, VERCEL_ENV: 'production ' }), null);
  assert.equal(lib._readEnv({ ...noVercel, HUTATSU_ADMIN_ALLOW_NONPROD: ' 1' }), null);
  assert.equal(lib._readEnv({ ...ENV, VERCEL_ENV: 'development' }), null);
  // M2: secret-shaped di NEXT_PUBLIC_* mana pun ditolak.
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: ENV.SUPABASE_SECRET_KEY }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_API_SECRET: 'nilai-biasa' }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SERVICE_ROLE: 'nilai-biasa' }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'eyJ' + 'a'.repeat(24) }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'sk-' + 'a'.repeat(20) }), null);
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'nilai-publik-biasa' }),
    'NEXT_PUBLIC jinak tetap boleh');
  // M2: whitespace URL/kedua kunci ditolak.
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: ' ' + ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY + ' ' }), null);
  assert.equal(lib._readEnv({ ...ENV, SUPABASE_SECRET_KEY: ENV.SUPABASE_SECRET_KEY + '\n' }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_URL: ' ' + ENV.NEXT_PUBLIC_SUPABASE_URL }), null);
  // M-3 re-review: nilai secret-shaped penyedia lain di NEXT_PUBLIC_*.
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'sk_' + 'live_' + 'a'.repeat(16) }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'sk-' + 'proj-' + 'a'.repeat(16) }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'sk-' + 'ant-' + 'a'.repeat(16) }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'sbp_' + 'a'.repeat(20) }), null);
  // M-3: nama NEXT_PUBLIC berbentuk secret ditolak walau nilai jinak.
  for (const name of ['NEXT_PUBLIC_API_TOKEN', 'NEXT_PUBLIC_CREDENTIAL_X',
      'NEXT_PUBLIC_PRIVATE_THING', 'NEXT_PUBLIC_API_KEY',
      'NEXT_PUBLIC_AUTH_URL', 'NEXT_PUBLIC_ENCRYPTION_X']) {
    assert.equal(lib._readEnv({ ...ENV, [name]: 'nilai-biasa' }), null, name);
  }
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_AUTHENTICATION_X: 'nilai-biasa' }), null);
  // M-3: karakter kontrol di URL/kedua kunci ditolak.
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY + '\u0000' }), null);
  assert.equal(lib._readEnv({ ...ENV, SUPABASE_SECRET_KEY: ENV.SUPABASE_SECRET_KEY + '\u007f' }), null);
  assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_SUPABASE_URL: ENV.NEXT_PUBLIC_SUPABASE_URL + '\u0001' }), null);
  assert.equal(lib._readEnv({ ...ENV, SUPABASE_SECRET_KEY: '\u001b' + ENV.SUPABASE_SECRET_KEY }), null);
});

await check('env: pola secret bersama diperluas ditolak di NEXT_PUBLIC_*', async () => {
  const joined = (...parts) => parts.join('');
  const values = [
    joined('sk_', 'test_', 'a'.repeat(16)),
    joined('rk_', 'live_', 'a'.repeat(16)),
    joined('rk_', 'test_', 'a'.repeat(16)),
    joined('wh', 'sec_', 'a'.repeat(16)),
    joined('gh', 'o_', 'a'.repeat(20)),
    joined('gh', 'u_', 'a'.repeat(20)),
    joined('github', '_pat_', 'a'.repeat(20)),
    joined('AK', 'IA', 'A'.repeat(16)),
    joined('AS', 'IA', 'A'.repeat(16)),
    joined('postgres', '://user:', 'pass@host/db'),
    joined('postgresql', '://user:', 'pass@host/db'),
    joined('mongodb', '://user:', 'pass@host/db'),
    joined('mongodb', '+srv://user:', 'pass@host/db'),
    joined('redis', '://user:', 'pass@host/db'),
    joined('rediss', '://user:', 'pass@host/db'),
    joined('Bear', 'er ', 'a'.repeat(20)),
    joined('bear', 'er ', 'a'.repeat(20)),
    joined('AI', 'za', 'a'.repeat(20)),
    joined('xai', '-', 'a'.repeat(20)),
    joined('hf', '_', 'a'.repeat(20)),
    joined('glpat', '-', 'a'.repeat(20)),
    joined('S', 'G.', 'a'.repeat(20), '.', 'b'.repeat(20)),
    joined('ya', '29.', 'a'.repeat(20)),
    joined('sb_', 'secret_', 'a'.repeat(16)),
    joined('sb_', 'publishable_', 'a'.repeat(16)),
  ];
  for (const value of values) {
    assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: value }), null,
      value.slice(0, 12));
  }
  // Publishable hanya sah persis di nama persisnya dengan nilai kunci
  // itu sendiri; salinan di nama publik lain ditolak.
  assert.equal(lib._readEnv({
    ...ENV, NEXT_PUBLIC_FOO: ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
  }), null);
  assert.ok(lib._readEnv(ENV));
});

await check('env: nama NEXT_PUBLIC diperluas ditolak, PUBLISHABLE_KEY persis sah', async () => {
  for (const name of [
      'NEXT_PUBLIC_FOO_KEY', 'NEXT_PUBLIC_DSN_X', 'NEXT_PUBLIC_WEBHOOK_X',
      'NEXT_PUBLIC_SIGNING_X', 'NEXT_PUBLIC_JWT_X', 'NEXT_PUBLIC_SESSION_X',
      'NEXT_PUBLIC_BEARER_X', 'NEXT_PUBLIC_PWD_X', 'NEXT_PUBLIC_PASS_X',
      'NEXT_PUBLIC_CERT_X', 'NEXT_PUBLIC_SALT_X', 'NEXT_PUBLIC_SEED_X',
      'NEXT_PUBLIC_SERVICE_X', 'NEXT_PUBLIC_ACCESS_X', 'NEXT_PUBLIC_ADMIN_X',
      'NEXT_PUBLIC_CONNECTION_X', 'NEXT_PUBLIC_DB_URL',
      'NEXT_PUBLIC_DB-URL', 'NEXT_PUBLIC_BOT_X', 'NEXT_PUBLIC_MASTER_X',
      'NEXT_PUBLIC_PUBLISHABLE_KEY_EVIL',
      'NEXT_PUBLIC_EVIL_PUBLISHABLE_KEY_SECRET']) {
    assert.equal(lib._readEnv({ ...ENV, [name]: 'nilai-biasa' }), null, name);
  }
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO_PUBLISHABLE_KEY: 'nilai-biasa' }),
    'akhiran _PUBLISHABLE_KEY persis bukan KEY terlarang');
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'nilai-publik-biasa' }));
});

await check('env: kontrol C1/bidi/ZWSP di nama/nilai/kunci ditolak', async () => {
  const controls = ['\u0080', '\u009f', '\u00ad', '\u200b', '\u200c',
    '\u200d', '\u200e', '\u200f', '\u202a', '\u202e', '\u2060',
    '\u2066', '\u2069', '\ufeff'];
  for (const ch of controls) {
    const label = 'U+' + ch.codePointAt(0).toString(16);
    assert.equal(lib._readEnv({
      ...ENV,
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
        ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY + ch,
    }), null, label + ' publishable');
    assert.equal(lib._readEnv({
      ...ENV, SUPABASE_SECRET_KEY: ENV.SUPABASE_SECRET_KEY + ch,
    }), null, label + ' secret');
    assert.equal(lib._readEnv({
      ...ENV, NEXT_PUBLIC_SUPABASE_URL: ENV.NEXT_PUBLIC_SUPABASE_URL + ch,
    }), null, label + ' url');
    assert.equal(lib._readEnv({
      ...ENV, NEXT_PUBLIC_FOO: 'nilai' + ch + 'biasa',
    }), null, label + ' nilai publik');
    assert.equal(lib._readEnv({
      ...ENV, ['NEXT_PUBLIC_FOO' + ch]: 'nilai-biasa',
    }), null, label + ' nama publik');
  }
  assert.equal(lib._readEnv({
    ...ENV, ['NEXT_PUBLIC' + '\u202e' + '_FOO']: 'nilai-biasa',
  }), null, 'bidi menyamar sebelum awalan NEXT_PUBLIC_');
});

await check('env: pola secret 15:09 ditolak di NEXT_PUBLIC_*', async () => {
  const joined = (...parts) => parts.join('');
  const values = [
    joined('eyJ', 'a'.repeat(12), '.', 'b'.repeat(12)),
    joined('eyJ', 'a'.repeat(12), '.', 'b'.repeat(12), '.',
      'c'.repeat(12)),
    joined('GOCSPX', '-', 'a'.repeat(20)),
    joined('npm', '_', 'a'.repeat(30)),
    joined('pypi', '-', 'a'.repeat(30)),
    joined('hooks', '.slack.com/services/T', 'A'.repeat(8),
      '/B', 'B'.repeat(8), '/', 'c'.repeat(16)),
    joined('-----BEGIN PGP ', 'PRIVATE KEY BLOCK-----'),
    joined('-----BEGIN PGP ', 'MESSAGE-----'),
    joined('amqp', '://user:', 'pass@host/vhost'),
    joined('mysql', '://user:', 'pass@host/db'),
    joined('ftp', '://user:', 'pass@host/path'),
    joined('custom+v1', '://user:', 'pass@host/path'),
  ];
  for (const value of values) {
    assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: value }), null,
      value.slice(0, 16));
  }
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'nilai-publik-biasa' }));
});

await check('env: NEXT_PUBLIC NFKD/spasi/invisible luas + tolak spasi', async () => {
  const joined = (...parts) => parts.join('');
  const secretShaped = joined('sk_', 'live_', 'a'.repeat(16));
  // Fullwidth (NFKD), spasi di tengah token, invisible luas di
  // tengah token: semua setara bentuk polosnya dan ditolak.
  assert.equal(lib._readEnv({
    ...ENV, NEXT_PUBLIC_FOO: 'ｓｋ＿ｌｉｖｅ＿' + 'ａ'.repeat(16),
  }), null, 'fullwidth');
  assert.equal(lib._readEnv({
    ...ENV, NEXT_PUBLIC_FOO: secretShaped.split('').join(' '),
  }), null, 'spasi di tengah token');
  for (const ch of ['\u034f', '\u061c', '\u115f', '\u17b4', '\u180e',
      '\u2064', '\u2800', '\u3164', '\ufe0f', '\uffa0', '\u00a0',
      '\u202f', '\u3000']) {
    assert.equal(lib._readEnv({
      ...ENV,
      NEXT_PUBLIC_FOO: 'sk_' + ch + 'live_' + ch + 'a'.repeat(16),
    }), null, 'invisible U+' + ch.codePointAt(0).toString(16));
  }
  // Nama publik menyamar fullwidth/spasi/invisible ditolak.
  assert.equal(lib._readEnv({
    ...ENV, ['ＮＥＸＴ＿ＰＵＢＬＩＣ＿ＦＯＯ']: secretShaped,
  }), null, 'nama fullwidth');
  assert.equal(lib._readEnv({
    ...ENV, ['NEXT_PUBLIC _FOO']: 'nilai-biasa',
  }), null, 'nama berspasi');
  assert.equal(lib._readEnv({
    ...ENV, ['NEXT_PUBLIC\u034f_FOO']: 'nilai-biasa',
  }), null, 'nama invisible luas');
  assert.equal(lib._readEnv({
    ...ENV, ['ＮＥＸＴ＿ＰＵＢＬＩＣ＿ＳＥＣＲＥＴ']: 'nilai-biasa',
  }), null, 'nama secret fullwidth');
  // Spasi apa pun di nilai publik ditolak, walau jinak.
  for (const value of ['nilai biasa', 'nilai\tbiasa', 'nilai\u00a0biasa',
      ' nilai-biasa', 'nilai-biasa ']) {
    assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: value }), null,
      JSON.stringify(value));
  }
  // Invisible luas/fullwidth di URL + kedua kunci ditolak.
  assert.equal(lib._readEnv({
    ...ENV,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
      ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY + '\ufe0f',
  }), null, 'publishable invisible luas');
  assert.equal(lib._readEnv({
    ...ENV, SUPABASE_SECRET_KEY: ENV.SUPABASE_SECRET_KEY + '\u034f',
  }), null, 'secret invisible luas');
  assert.equal(lib._readEnv({
    ...ENV, NEXT_PUBLIC_SUPABASE_URL: ENV.NEXT_PUBLIC_SUPABASE_URL + '\u061c',
  }), null, 'url invisible luas');
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'nilai-publik-biasa' }),
    'publik jinak tanpa spasi tetap boleh');
});

await check('env: secret provider 15:22 ditolak di NEXT_PUBLIC_*', async () => {
  const joined = (...parts) => parts.join('');
  const values = [
    joined('discord', '.com/api/webhooks/123456789/', 'a'.repeat(24)),
    joined('a'.repeat(24), '.', 'b'.repeat(6), '.', 'c'.repeat(27)),
    joined('mfa', '.', 'a'.repeat(40)),
    joined('123456789', ':AA', 'a'.repeat(33)),
    joined('shpat', '_', 'a'.repeat(20)),
    joined('dop', '_v1_', 'a'.repeat(20)),
    joined('lin', '_api_', 'a'.repeat(20)),
    joined('ntn', '_', 'a'.repeat(20)),
    joined('hvs', '.', 'a'.repeat(20)),
    joined('xapp', '-', 'a'.repeat(20)),
    joined('glrt', '-', 'a'.repeat(20)),
    joined('Account', 'Key=', 'A'.repeat(32), '=='),
    joined('api', '_key=', 'a'.repeat(16)),
    joined('Bas', 'ic ', 'dXNlcjpwYXNzd29yZA=='),
    joined('SK_', 'LIVE_', 'a'.repeat(16)),
    joined('Sk_', 'LiVe_', 'a'.repeat(16)),
    joined('https://', ':pass@host/db'),
    joined('https://user', ':@host/db'),
    joined('https://', ':@host/db'),
    joined('//', ':pass@host/db'),
    joined('custom', '://:pass@host/db'),
    joined('https:', '\\\\user', ':pass@host/db'),
    joined('https://', 'user@host/db'),
  ];
  for (const value of values) {
    assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: value }), null,
      value.slice(0, 16));
  }
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'nilai-publik-biasa' }));
});

await check('env: secret 15:42 apikey/provider/URL 0-1 slash/NFKD', async () => {
  const joined = (...parts) => parts.join('');
  const values = [
    joined('api', 'key=', 'a'.repeat(16)),
    joined('api', 'Key=', 'a'.repeat(16)),
    joined('API', 'KEY=', 'a'.repeat(16)),
    joined('apikey', ':', 'a'.repeat(16)),
    joined('api', 'Key:', 'a'.repeat(16)),
    joined('re_', 'a'.repeat(24)),
    joined('sq0', 'atp-', 'a'.repeat(24)),
    joined('sq0', 'csp-', 'a'.repeat(24)),
    joined('AGE-SECRET', '-KEY-', 'A'.repeat(24)),
    joined('SK', '0123456789abcdef'.repeat(2)),
    joined('secret_', 'a'.repeat(24)),
    joined('https:', 'user:', 'pass@host/db'),
    joined('https:/', 'user:', 'pass@host/db'),
    joined('https:\\', 'user:', 'pass@host/db'),
    joined('https:', 'user@host/db'),
    joined('ftp:/', 'user@host/path'),
    joined('custom:', ':pass@host/db'),
    // Precomposed: NFKD mengurai lalu Mn dibuang, setara polos.
    joined('\u015b', 'k_live_', 'a'.repeat(16)),
    joined('sk_liv', '\u00e8_', 'a'.repeat(16)),
    joined('\u0159', 'e_', 'a'.repeat(24)),
  ];
  for (const value of values) {
    assert.equal(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: value }), null,
      value.slice(0, 16));
  }
  // Nama/kunci precomposed ditolak; nilai jinak precomposed boleh.
  assert.equal(lib._readEnv({
    ...ENV, ['NEXT_PUBLIC_\u015aECRET']: 'nilai-biasa',
  }), null, 'nama precomposed');
  assert.equal(lib._readEnv({
    ...ENV,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
      ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY + '\u00e9',
  }), null, 'publishable precomposed');
  assert.equal(lib._readEnv({
    ...ENV, SUPABASE_SECRET_KEY: ENV.SUPABASE_SECRET_KEY + '\u00e9',
  }), null, 'secret precomposed');
  assert.ok(lib._readEnv({
    ...ENV, NEXT_PUBLIC_FOO: 'caf\u00e9-publik',
  }), 'nilai jinak precomposed tetap boleh');
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'nilai-publik-biasa' }));
  assert.ok(lib._readEnv({
    ...ENV, NEXT_PUBLIC_FOO: 'mailto:owner@example.com',
  }), 'mailto email publik tetap boleh');
});

await check('env: invisible tag/variation astral + Mn/Me/Cf ditolak', async () => {
  const secretShaped = ['sk_', 'live_', 'a'.repeat(16)].join('');
  const invisibles = ['\ufff0', '\ufff8', '\u{e0001}', '\u{e0020}',
    '\u{e007f}', '\u{e0100}', '\u{e01ef}', '\u0301', '\u20dd',
    '\u00ad', '\u2060'];
  for (const ch of invisibles) {
    const label = 'U+' + ch.codePointAt(0).toString(16);
    assert.equal(lib._readEnv({
      ...ENV,
      NEXT_PUBLIC_FOO: 'sk_' + ch + 'live_' + ch + 'a'.repeat(16),
    }), null, label + ' secret-shaped');
    assert.equal(lib._readEnv({
      ...ENV, ['NEXT_PUBLIC_FOO' + ch]: 'nilai-biasa',
    }), null, label + ' nama publik');
    assert.equal(lib._readEnv({
      ...ENV,
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
        ENV.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY + ch,
    }), null, label + ' publishable');
    assert.equal(lib._readEnv({
      ...ENV, SUPABASE_SECRET_KEY: ENV.SUPABASE_SECRET_KEY + ch,
    }), null, label + ' secret');
    assert.equal(lib._readEnv({
      ...ENV, NEXT_PUBLIC_SUPABASE_URL: ENV.NEXT_PUBLIC_SUPABASE_URL + ch,
    }), null, label + ' url');
  }
  assert.ok(secretShaped.length > 20);
  assert.ok(lib._readEnv({ ...ENV, NEXT_PUBLIC_FOO: 'nilai-publik-biasa' }));
});

await check('login: body stream tanpa Buffer, chunk terbelah + oversize', async () => {
  const { fetchImpl } = fakeFetch();
  const payload = JSON.stringify({
    email: 'owner@example.com', password: 'password-uji',
  });
  const streamReq = (chunks) => {
    const handlers = {};
    return {
      method: 'POST', url: '/api/admin/login',
      headers: {
        host: 'hutatsu.vercel.app', origin: 'https://hutatsu.vercel.app',
        'content-type': 'application/json', 'user-agent': 'probe/1.0',
      },
      socket: { remoteAddress: '203.0.113.7' },
      setEncoding(enc) { assert.equal(enc, 'utf8'); },
      destroy() { this.destroyed = true; },
      on(event, fn) {
        handlers[event] = fn;
        if (event === 'end') {
          for (const chunk of chunks) handlers.data(chunk);
          fn();
        }
        return this;
      },
    };
  };
  const res = mockRes();
  await lib.handleLogin(
    streamReq([payload.slice(0, 10), payload.slice(10)]),
    res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 200, 'body stream JSON terbaca utuh');
  lib._resetRate();
  const resBig = mockRes();
  await lib.handleLogin(
    streamReq(['x'.repeat(4097)]), resBig,
    { fetch: fetchImpl, env: ENV });
  assert.equal(resBig.statusCode, 401, 'body stream oversize ditolak');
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
  assert.ok(cookie.includes('HttpOnly; Secure; SameSite=Strict'));
  assert.ok(!cookie.includes('SameSite=Lax'));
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

await check('clientIp: x-vercel > x-real-ip > x-forwarded-for > socket', async () => {
  const base = { socket: { remoteAddress: '203.0.113.7' } };
  assert.equal(lib._clientIp({ ...base, headers: {
    'x-vercel-forwarded-for': '198.51.100.1, 10.0.0.1',
    'x-real-ip': '198.51.100.2', 'x-forwarded-for': '198.51.100.3',
  } }), '198.51.100.1');
  assert.equal(lib._clientIp({ ...base, headers: {
    'x-real-ip': '198.51.100.2', 'x-forwarded-for': '198.51.100.3',
  } }), '198.51.100.2');
  assert.equal(lib._clientIp({ ...base, headers: {
    'x-vercel-forwarded-for': 'bukan-ip',
    'x-forwarded-for': '198.51.100.3, 10.0.0.9',
  } }), '198.51.100.3', 'nilai bukan-IP jatuh ke header berikut');
  assert.equal(lib._clientIp({ ...base, headers: {
    'x-forwarded-for': '999.1.1.1',
  } }), '203.0.113.7');
  assert.equal(lib._clientIp({ ...base, headers: {} }), '203.0.113.7');
});

await check('eviction: bucket 429 tidak ter-reset banjir bucket baru', async () => {
  const now = 1000000;
  assert.equal(lib._rateLimited('korban', 2, 300000, now), false);
  assert.equal(lib._rateLimited('korban', 2, 300000, now), false);
  assert.equal(lib._rateLimited('korban', 2, 300000, now), true, 'korban terkunci');
  for (let i = 0; i < 10050; i += 1) {
    lib._rateLimited('banjir-' + i, 10, 300000, now);
  }
  assert.ok(lib._rateBucketCount() <= 10000, 'cap keras bucket');
  assert.equal(lib._rateLimited('korban', 2, 300000, now), true,
    'bucket terkunci tidak di-evict/reset');
});

await check('cap keras penuh terkunci: kunci baru fail-closed 429', async () => {
  const now = 2000000;
  for (let i = 0; i < 10000; i += 1) {
    assert.equal(lib._rateLimited('kunci-' + i, 1, 300000, now), false);
  }
  assert.equal(lib._rateBucketCount(), 10000);
  assert.equal(lib._rateLimited('pendatang-baru', 1, 300000, now), true,
    'penuh terkunci = fail-closed, bukan evict bucket 429');
  assert.equal(lib._rateBucketCount(), 10000);
  assert.equal(lib._rateLimited('kunci-0', 1, 300000, now), true);
  // Sesudah jendela lewat bucket kedaluwarsa boleh di-evict.
  assert.equal(lib._rateLimited('pendatang-baru', 1, 300000, now + 300001), false);
});

await check('audit denied unauth: bucket terpisah maks 5, respons tetap 401', async () => {
  const { fetchImpl, calls } = fakeFetch({ loginOk: false });
  for (let i = 0; i < 8; i += 1) {
    const res = mockRes();
    await lib.handleLogin(req({
      method: 'POST', url: '/api/admin/login',
      origin: 'https://hutatsu.vercel.app',
      body: { email: 'gagal' + i + '@example.com', password: 'salah' },
    }), res, { fetch: fetchImpl, env: ENV });
    assert.equal(res.statusCode, 401);
  }
  const audits = calls.filter((c) => c.method === 'POST'
    && c.path.startsWith('/rest/v1/admin_audit_log'));
  assert.equal(audits.length, 5, 'audit unauth dibatasi 5/5mnt/IP');
  assert.equal(JSON.parse(audits[0].body).action, 'denied');
});

await check('audit denied terautentikasi: bucket ketat 5/user+IP, respons tetap 403', async () => {
  // Non-admin aal2 berulang: audit denied mentok 5 walau 8 percobaan.
  const data = fakeFetch();
  for (let i = 0; i < 8; i += 1) {
    const res = mockRes();
    await lib.handleOverview(req({ cookie: tokenOther }), res,
      { fetch: data.fetchImpl, env: ENV });
    assert.equal(res.statusCode, 403);
  }
  const dataAudits = data.calls.filter((c) => c.method === 'POST'
    && c.path.startsWith('/rest/v1/admin_audit_log'));
  assert.equal(dataAudits.length, 5, 'audit denied auth dibatasi 5/5mnt');
  assert.equal(JSON.parse(dataAudits[0].body).actor_user_id, OTHER_ID);
  // MFA kode salah berulang (bucket sama, user+IP sama): tetap 5.
  lib._resetRate();
  const mfa = fakeFetch();
  for (let i = 0; i < 8; i += 1) {
    const res = mockRes();
    await lib.handleMfa(req({
      method: 'POST', url: '/api/admin/mfa', cookie: tokenAal1,
      origin: 'https://hutatsu.vercel.app', body: { code: '000000' },
    }), res, { fetch: mfa.fetchImpl, env: ENV });
    assert.equal(res.statusCode, 403);
  }
  const mfaAudits = mfa.calls.filter((c) => c.method === 'POST'
    && c.path.startsWith('/rest/v1/admin_audit_log'));
  assert.equal(mfaAudits.length, 5, 'audit denied MFA dibatasi 5/5mnt');
});

await check('logout: audit + cookie Strict dibersihkan, scope local', async () => {
  const { fetchImpl, calls } = fakeFetch();
  const res = mockRes();
  await lib.handleLogout(req({
    method: 'POST', url: '/api/admin/logout', cookie: tokenAal2,
    origin: 'https://hutatsu.vercel.app', body: {},
  }), res, { fetch: fetchImpl, env: ENV });
  assert.equal(res.statusCode, 200);
  assert.ok(res.headers['set-cookie'].includes('SameSite=Strict'));
  assert.ok(res.headers['set-cookie'].includes('Max-Age=0'));
  assert.ok(calls.some((c) => c.path.startsWith('/auth/v1/logout?scope=local')));
  const audit = calls.find((c) => c.method === 'POST'
    && c.path.startsWith('/rest/v1/admin_audit_log'));
  assert.ok(audit, 'audit logout wajib');
  const payload = JSON.parse(audit.body);
  assert.equal(payload.action, 'logout');
  assert.equal(payload.actor_user_id, ADMIN_ID);
  assert.equal(payload.result, 'ok');
});

await check('logout rate-limit 20/IP lalu 429 + cookie tetap dibersihkan', async () => {
  const { fetchImpl, calls } = fakeFetch();
  let last;
  for (let i = 0; i < 21; i += 1) {
    last = mockRes();
    await lib.handleLogout(req({
      method: 'POST', url: '/api/admin/logout',
      origin: 'https://hutatsu.vercel.app', body: {},
    }), last, { fetch: fetchImpl, env: ENV });
  }
  assert.equal(last.statusCode, 429);
  assert.ok(last.headers['set-cookie'].includes('Max-Age=0'));
  assert.equal(calls.length, 0, 'logout tanpa token nol upstream');
});

console.log('PROBE OK', passed + '/' + passed);
