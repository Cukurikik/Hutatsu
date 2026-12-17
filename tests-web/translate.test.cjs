'use strict';
/* Test web V4 proxy translator. Jalankan: node --test tests-web/
 * Tanpa jaringan & tanpa paket provider asli: provider/JWKS di-inject. */
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const core = require('../site/api/_lib/core.cjs');

const BASE_ENV = {
  TRANSLATE_ENABLED: 'true',
  SUPABASE_URL: 'https://example.supabase.co',
  TRANSLATE_CACHE_HMAC_SECRET: 'test-hmac-secret-not-real',
};

function fakeProvider(name, impl, configured = true) {
  return { [name]: { configured, translate: impl } };
}
function makeService(env, deps = {}) {
  const logs = [];
  const svc = core.createService({ ...BASE_ENV, ...env }, {
    log: (l) => logs.push(l),
    verifyJwt: async () => ({ sub: 'user-1', anonymous: false }),
    providers: fakeProvider('google-translate-api-x',
      async (texts) => texts.map((t) => `ID:${t}`)),
    ...deps,
  });
  return { svc, logs };
}
function mockRes() {
  return {
    statusCode: 0, headers: {}, body: '',
    setHeader(k, v) { this.headers[k.toLowerCase()] = v; },
    end(b) { this.body = b || ''; },
  };
}
function mockReq(body, headers = {}) {
  return {
    method: 'POST', body,
    headers: { authorization: 'Bearer x', ...headers },
    socket: { remoteAddress: '203.0.113.9' },
  };
}
const validBody = {
  source: 'en', target: 'id', contentType: 'subtitle',
  segments: [{ id: 's1', text: 'Hello' }, { id: 's2', text: 'World' }],
};

test('kontrak: batch valid -> translated per segmen', async () => {
  const { svc } = makeService();
  const res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 200);
  const p = JSON.parse(res.body);
  assert.equal(p.provider, 'google-translate-api-x');
  assert.deepEqual(p.segments.map((s) => s.status),
    ['translated', 'translated']);
  assert.equal(p.segments[0].text, 'ID:Hello');
  assert.equal(res.headers['cache-control'], 'no-store');
});

test('validasi: 101 segmen -> 413, >20000 char -> 413, bahasa asing -> 400', async () => {
  const { svc } = makeService();
  let res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody,
    segments: Array.from({ length: 101 }, (_, i) => ({ id: `s${i}`, text: 'a' })),
  }), res, svc);
  assert.equal(res.statusCode, 413);
  res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody,
    segments: Array.from({ length: 21 }, (_, i) =>
      ({ id: `s${i}`, text: 'a'.repeat(1000) })),
  }), res, svc);
  assert.equal(res.statusCode, 413);
  res = mockRes();
  await core.handleTranslate(mockReq({ ...validBody, target: 'xx' }), res, svc);
  assert.equal(res.statusCode, 400);
  res = mockRes();
  await core.handleTranslate(mockReq({ ...validBody, target: 'auto' }), res, svc);
  assert.equal(res.statusCode, 400);
  res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody,
    segments: [{ id: 'a', text: 'x' }, { id: 'a', text: 'y' }],
  }), res, svc);
  assert.equal(res.statusCode, 400);
});

test('fail-closed: kill switch & auth belum dikonfigurasi -> 503', async () => {
  let { svc } = makeService({ TRANSLATE_ENABLED: 'false' });
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 503);
  assert.equal(JSON.parse(res.body).error.code, 'disabled');

  ({ svc } = makeService({ SUPABASE_URL: '' }));
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 503);
  assert.equal(JSON.parse(res.body).error.code, 'auth_not_configured');
});

test('auth: tanpa token -> 401; tamu ditolak default, diterima bila env', async () => {
  let { svc } = makeService();
  let res = mockRes();
  await core.handleTranslate(
    { method: 'POST', body: validBody, headers: {}, socket: {} }, res, svc);
  assert.equal(res.statusCode, 401);

  const guest = { verifyJwt: async () => ({ sub: 'g1', anonymous: true }) };
  ({ svc } = makeService({}, guest));
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 403);

  ({ svc } = makeService({ TRANSLATE_ALLOW_ANONYMOUS: 'true' }, guest));
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 200);
});

test('JWT JWKS lokal: RS256 valid lolos, exp/iss/aud salah ditolak', async () => {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa',
    { modulusLength: 2048 });
  const jwk = { ...publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256' };
  const config = core.readConfig(BASE_ENV);
  const verify = core.createJwksVerifier(config, async () => ({
    ok: true, json: async () => ({ keys: [jwk] }),
  }));
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const sign = (payload) => {
    const head = b64({ alg: 'RS256', kid: 'k1', typ: 'JWT' });
    const body = b64(payload);
    const sig = crypto.sign('RSA-SHA256',
      Buffer.from(`${head}.${body}`), privateKey).toString('base64url');
    return `${head}.${body}.${sig}`;
  };
  const now = Math.floor(Date.now() / 1000);
  const good = {
    iss: 'https://example.supabase.co/auth/v1', aud: 'authenticated',
    sub: 'u-9', exp: now + 600, role: 'authenticated',
  };
  assert.equal((await verify(sign(good))).sub, 'u-9');
  await assert.rejects(verify(sign({ ...good, exp: now - 1 })), /Token/);
  await assert.rejects(verify(sign({ ...good, iss: 'https://evil.test' })), /Token/);
  await assert.rejects(verify(sign({ ...good, aud: 'anon' })), /Token/);
  await assert.rejects(verify('bukan.jwt'), /Token/);
});

test('upstream mati semua -> untranslated, teks sumber tidak menyamar', async () => {
  const { svc } = makeService({}, {
    providers: fakeProvider('google-translate-api-x', async () => {
      throw Object.assign(new Error('upstream 503'), { status: 503 });
    }),
  });
  const res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 200);
  const p = JSON.parse(res.body);
  assert.equal(p.provider, null);
  assert.deepEqual(p.segments, [
    { id: 's1', status: 'untranslated', text: null },
    { id: 's2', status: 'untranslated', text: null },
  ]);
  assert.ok(!res.body.includes('Hello'));
});

test('fallback: utama 429 -> breaker terbuka, fallback menjawab jujur', async () => {
  let googleCalls = 0;
  const { svc } = makeService({}, {
    providers: {
      'google-translate-api-x': {
        configured: true,
        translate: async () => {
          googleCalls += 1;
          throw Object.assign(new Error('upstream 429'), { status: 429 });
        },
      },
      'deep-translator': {
        configured: true,
        translate: async (texts) => texts.map((t) => `DT:${t}`),
      },
    },
  });
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  let p = JSON.parse(res.body);
  assert.equal(p.provider, 'deep-translator');
  assert.equal(p.segments[0].text, 'DT:Hello');
  // Request kedua: breaker google terbuka, tidak ditembak lagi.
  res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody, segments: [{ id: 'x', text: 'Again' }],
  }), res, svc);
  p = JSON.parse(res.body);
  assert.equal(p.provider, 'deep-translator');
  assert.equal(googleCalls, 1);
});

test('cache HMAC: request sama kedua cached; user_text tidak di-cache', async () => {
  let calls = 0;
  const { svc } = makeService({}, {
    providers: fakeProvider('google-translate-api-x', async (texts) => {
      calls += 1;
      return texts.map((t) => `ID:${t}`);
    }),
  });
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  const p = JSON.parse(res.body);
  assert.equal(p.cached, true);
  assert.deepEqual(p.segments.map((s) => s.status), ['cached', 'cached']);
  assert.equal(calls, 1);
  // Kunci cache tidak memuat teks mentah.
  res = mockRes();
  await core.handleTranslate(mockReq({ ...validBody, contentType: 'user_text' }),
    res, svc);
  assert.equal(calls, 2);
});

test('rate-limit karakter -> 429 + Retry-After', async () => {
  const { svc } = makeService({ TRANSLATE_QUOTA_USER_CHARS_PER_DAY: '5' });
  const res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc); // 10 char > 5
  assert.equal(res.statusCode, 429);
  assert.ok(Number(res.headers['retry-after']) > 0);
});

test('idempotency: replay tanpa upstream, body beda -> 409', async () => {
  let calls = 0;
  const { svc } = makeService({}, {
    providers: fakeProvider('google-translate-api-x', async (texts) => {
      calls += 1;
      return texts.map((t) => `ID:${t}`);
    }),
  });
  const h = { 'idempotency-key': 'key-123' };
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody, h), res, svc);
  const first = res.body;
  res = mockRes();
  await core.handleTranslate(mockReq(validBody, h), res, svc);
  assert.equal(res.body, first);
  assert.equal(calls, 1);
  res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody, segments: [{ id: 'z', text: 'Lain' }],
  }, h), res, svc);
  assert.equal(res.statusCode, 409);
});

test('placeholder subtitle utuh; marker hilang -> untranslated', async () => {
  const { svc } = makeService({}, {
    providers: fakeProvider('google-translate-api-x',
      async (texts) => texts.map((t) => t.replace('Hello', 'Halo'))),
  });
  let res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody,
    segments: [{ id: 's1', text: '{\\an8}<i>Hello</i> {name}' }],
  }), res, svc);
  assert.equal(JSON.parse(res.body).segments[0].text,
    '{\\an8}<i>Halo</i> {name}');

  const bad = makeService({}, {
    providers: fakeProvider('google-translate-api-x',
      async () => ['tanpa marker']),
  });
  res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody, segments: [{ id: 's1', text: '<i>Hello</i>' }],
  }), res, bad.svc);
  assert.equal(JSON.parse(res.body).segments[0].status, 'untranslated');
});

test('canary: teks/JWT/IP mentah tidak muncul di log', async () => {
  const canary = 'CANARY-RAHASIA-12345';
  const { svc, logs } = makeService();
  const res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody, segments: [{ id: 's1', text: canary }],
  }, { authorization: 'Bearer JWT-CANARY-67890' }), res, svc);
  const blob = JSON.stringify(logs);
  assert.ok(!blob.includes(canary));
  assert.ok(!blob.includes('JWT-CANARY'));
  assert.ok(!blob.includes('203.0.113.9'));
  assert.ok(!blob.includes('user-1'));
  assert.equal(logs.length, 1);
  assert.equal(logs[0].route, 'translate');
});

test('languages CDN cache & health tanpa upstream', async () => {
  const { svc } = makeService();
  let res = mockRes();
  core.handleLanguages({ method: 'GET', headers: {} }, res);
  assert.equal(res.statusCode, 200);
  assert.match(res.headers['cache-control'], /s-maxage=86400/);
  const langs = JSON.parse(res.body).languages;
  assert.ok(langs.some((l) => l.code === 'id'));
  assert.ok(langs.some((l) => l.code === 'auto'));

  res = mockRes();
  core.handleHealth({ method: 'GET', headers: {} }, res, svc);
  const h = JSON.parse(res.body);
  assert.equal(h.ok, true);
  assert.equal(h.store, 'memory'); // tanpa env Upstash: degradasi jujur
  assert.equal(h.providers[0].breaker, 'closed');
});

test('Lingva: default mati, publik ditolak, owner+flag diterima', () => {
  const mk = (env) => core.createProviders(core.readConfig(env),
    { fetchImpl: async () => ({ ok: true, json: async () => ({}) }) }).lingva;
  assert.equal(mk({}).configured, false);
  assert.equal(mk({
    LINGVA_BASE_URL: 'https://lingva.ml', LINGVA_OWNER_INSTANCE: 'true',
  }).configured, false);
  assert.equal(mk({
    LINGVA_BASE_URL: 'https://translate.example.com',
  }).configured, false); // tanpa flag owner
  assert.equal(mk({
    LINGVA_BASE_URL: 'https://translate.example.com',
    LINGVA_OWNER_INSTANCE: 'true',
  }).configured, true);
  assert.equal(mk({
    LINGVA_BASE_URL: 'http://translate.example.com',
    LINGVA_OWNER_INSTANCE: 'true',
  }).configured, false); // wajib HTTPS
});

test('deep-translator stub jujur tanpa env layanan Python', () => {
  const providers = core.createProviders(core.readConfig({}),
    { fetchImpl: async () => ({ ok: true, json: async () => ({}) }) });
  assert.equal(providers['deep-translator'].configured, false);
  assert.equal(providers['google-translate-api-x'].configured, true);
});

test('Upstash mati -> degradasi tanpa-cache, bukan error pengguna', async () => {
  const { svc } = makeService({
    UPSTASH_REDIS_REST_URL: 'https://upstash.example',
    UPSTASH_REDIS_REST_TOKEN: 'token-uji',
  }, { fetchImpl: async () => { throw new Error('down'); } });
  const res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 200);
  assert.equal(JSON.parse(res.body).segments[0].status, 'translated');
});

test('log error allowlist: 401 tercatat tanpa token', async () => {
  const { svc, logs } = makeService();
  const res = mockRes();
  await core.handleTranslate(
    { method: 'POST', body: validBody, headers: {}, socket: {} }, res, svc);
  assert.equal(res.statusCode, 401);
  assert.equal(logs.length, 1);
  assert.equal(logs[0].errorCode, 'unauthorized');
  assert.deepEqual(Object.keys(logs[0]).sort(),
    ['errorCode', 'requestId', 'route', 'status']);
});
