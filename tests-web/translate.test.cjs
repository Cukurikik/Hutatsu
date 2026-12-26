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
    headers: { authorization: 'Bearer x',
      'content-type': 'application/json', ...headers },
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
    { id: 's1', status: 'untranslated', text: null, provider: null },
    { id: 's2', status: 'untranslated', text: null, provider: null },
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
  // Mode memori = degraded jujur: ok false + HTTP 503 + no-store.
  assert.equal(h.ok, false);
  assert.equal(res.statusCode, 503);
  assert.equal(res.headers['cache-control'], 'no-store');
  assert.equal(h.degraded, true);
  assert.ok(h.degradedReasons.includes('store_memory_degraded'));
  assert.equal(h.store, 'memory');
  assert.equal(h.storeProductionReady, false);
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
  // M5: google hanya terkonfigurasi bila paket bisa di-require/di-inject.
  // require.resolve dari lokasi core.cjs yang sebenarnya (jujur:
  // membuktikan ter-resolve, bukan require()/upstream sehat).
  let resolvable = true;
  try { require.resolve('google-translate-api-x',
    { paths: [require('node:path').join(__dirname, '../site/api/_lib')] }); }
  catch { resolvable = false; }
  assert.equal(providers['google-translate-api-x'].configured, resolvable);
  const injected = core.createProviders(core.readConfig({}), {
    fetchImpl: async () => ({ ok: true, json: async () => ({}) }),
    googleTranslate: async () => [],
  });
  assert.equal(injected['google-translate-api-x'].configured, true);
});

test('M4: Upstash mati -> kuota fail-closed 503, bukan degradasi memori', async () => {
  const { svc } = makeService({
    UPSTASH_REDIS_REST_URL: 'https://upstash.example.com',
    UPSTASH_REDIS_REST_TOKEN: 'token-uji',
  }, { fetchImpl: async () => { throw new Error('down'); } });
  const res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 503);
  assert.equal(JSON.parse(res.body).error.code, 'store_unavailable');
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

/* ---------- regresi review V4 M1-M5 + LOW ---------- */
const fs = require('node:fs');
const path = require('node:path');

test('M1: kid-miss force-refresh cooldown+single-flight+negative cache', async () => {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa',
    { modulusLength: 2048 });
  const jwk = { ...publicKey.export({ format: 'jwk' }), kid: 'k1' };
  let fetches = 0;
  const verify = core.createJwksVerifier(core.readConfig(BASE_ENV),
    async (url, opts) => {
      fetches += 1;
      assert.equal(opts.redirect, 'error'); // M3
      await new Promise((r) => setTimeout(r, 20));
      return { ok: true, json: async () => ({ keys: [jwk] }) };
    });
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const mk = (kid) => {
    const head = b64({ alg: 'RS256', kid, typ: 'JWT' });
    const body = b64({ iss: 'https://example.supabase.co/auth/v1',
      aud: 'authenticated', sub: 'u', exp: now + 600 });
    const sig = crypto.sign('RSA-SHA256',
      Buffer.from(`${head}.${body}`), privateKey).toString('base64url');
    return `${head}.${body}.${sig}`;
  };
  // 10 kid asing bersamaan: 1 fetch awal + maks 1 force-refresh.
  const results = await Promise.allSettled(
    Array.from({ length: 10 }, (_, i) => verify(mk(`asing-${i}`))));
  assert.ok(results.every((r) => r.status === 'rejected'));
  assert.ok(fetches <= 2, `fetch JWKS ${fetches} > 2`);
  const after = fetches;
  await assert.rejects(verify(mk('asing-baru'))); // cooldown: tanpa fetch
  await assert.rejects(verify(mk('asing-0'))); // negative cache
  assert.equal(fetches, after);
  assert.equal((await verify(mk('k1'))).sub, 'u'); // kid sah tetap lolos
});

test('M2: replay idempotency kena limit request sebelum replay', async () => {
  let calls = 0;
  const { svc } = makeService({ TRANSLATE_RATE_LIMIT_USER_PER_MIN: '1' }, {
    providers: fakeProvider('google-translate-api-x', async (texts) => {
      calls += 1;
      return texts.map((t) => `ID:${t}`);
    }),
  });
  const h = { 'idempotency-key': 'k-limit' };
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody, h), res, svc);
  assert.equal(res.statusCode, 200);
  res = mockRes();
  await core.handleTranslate(mockReq(validBody, h), res, svc);
  assert.equal(res.statusCode, 429); // replay tidak gratis dari limit request
  assert.equal(calls, 1);
});

test('M2: request bersamaan kunci sama -> satu jalan, satu 409', async () => {
  let release;
  const gate = new Promise((r) => { release = r; });
  const { svc } = makeService({}, {
    providers: fakeProvider('google-translate-api-x', async (texts) => {
      await gate;
      return texts.map((t) => `ID:${t}`);
    }),
  });
  const h = { 'idempotency-key': 'k-race' };
  const r1 = mockRes(); const r2 = mockRes();
  const p1 = core.handleTranslate(mockReq(validBody, h), r1, svc);
  await new Promise((r) => setTimeout(r, 30));
  await core.handleTranslate(mockReq(validBody, h), r2, svc);
  assert.equal(r2.statusCode, 409);
  assert.equal(JSON.parse(r2.body).error.code, 'idempotency_in_progress');
  release();
  await p1;
  assert.equal(r1.statusCode, 200);
  const r3 = mockRes();
  await core.handleTranslate(mockReq(validBody, h), r3, svc);
  assert.equal(r3.statusCode, 200);
  assert.equal(r3.body, r1.body); // replay sesudah selesai
});

test('M3: https wajib, IP privat/link-local ditolak, flag dev pengecualian', () => {
  const cfg = (env) => core.readConfig({ ...BASE_ENV, ...env });
  assert.equal(cfg({ SUPABASE_URL: 'http://example.supabase.co' })
    .authConfigured, false);
  assert.equal(cfg({ SUPABASE_URL: 'https://169.254.169.254' })
    .authConfigured, false);
  assert.equal(cfg({ SUPABASE_URL: 'https://10.0.0.5' }).authConfigured, false);
  assert.equal(cfg({ SUPABASE_URL: 'https://[::1]' }).authConfigured, false);
  assert.equal(cfg({ SUPABASE_URL: 'https://user:pass@example.supabase.co' })
    .authConfigured, false);
  const dev = cfg({ SUPABASE_URL: 'http://127.0.0.1:54321',
    TRANSLATE_ALLOW_PRIVATE_UPSTREAM: 'true' });
  assert.equal(dev.authConfigured, true);
  // Upstash privat/http -> invalid (fail-closed), bukan diam-diam memori.
  assert.equal(cfg({ UPSTASH_REDIS_REST_URL: 'http://upstash.example.com',
    UPSTASH_REDIS_REST_TOKEN: 't' }).upstashInvalid, true);
  assert.equal(cfg({ UPSTASH_REDIS_REST_URL: 'https://192.168.1.9',
    UPSTASH_REDIS_REST_TOKEN: 't' }).upstashInvalid, true);
  // deep-translator http/privat tidak terkonfigurasi.
  const prov = (env) => core.createProviders(cfg(env),
    { fetchImpl: async () => ({ ok: true, json: async () => ({}) }) });
  assert.equal(prov({ DEEP_TRANSLATOR_BASE_URL: 'http://deep.example.com',
    DEEP_TRANSLATOR_SHARED_TOKEN: 't' })['deep-translator'].configured, false);
  assert.equal(prov({ DEEP_TRANSLATOR_BASE_URL: 'https://172.16.0.9',
    DEEP_TRANSLATOR_SHARED_TOKEN: 't' })['deep-translator'].configured, false);
  assert.equal(prov({ DEEP_TRANSLATOR_BASE_URL: 'https://deep.example.com',
    DEEP_TRANSLATOR_SHARED_TOKEN: 't' })['deep-translator'].configured, true);
});

test('M3: fetch deep/lingva/upstash redirect error', async () => {
  const seen = [];
  const fetchImpl = async (url, opts) => {
    seen.push(opts && opts.redirect);
    return { ok: true, json: async () => (
      String(url).includes('/pipeline')
        ? [{ result: 1 }] : { texts: ['x'], translation: 'x' }) };
  };
  const config = core.readConfig({ ...BASE_ENV,
    DEEP_TRANSLATOR_BASE_URL: 'https://deep.example.com',
    DEEP_TRANSLATOR_SHARED_TOKEN: 't',
    LINGVA_BASE_URL: 'https://translate.example.com',
    LINGVA_OWNER_INSTANCE: 'true',
    UPSTASH_REDIS_REST_URL: 'https://upstash.example.com',
    UPSTASH_REDIS_REST_TOKEN: 't' });
  const providers = core.createProviders(config, { fetchImpl });
  await providers['deep-translator'].translate(['a'], 'en', 'id', 1000);
  await providers.lingva.translate(['a'], 'en', 'id', 1000);
  const store = core.createStore(config, fetchImpl);
  await store.incrBy('k', 1, 60);
  assert.deepEqual(seen, ['error', 'error', 'error']);
});

test('M4: pipeline error diperiksa, Lua atomik, Map cap+evict', async () => {
  const config = core.readConfig({ ...BASE_ENV,
    UPSTASH_REDIS_REST_URL: 'https://upstash.example.com',
    UPSTASH_REDIS_REST_TOKEN: 't' });
  let commands = null;
  const okStore = core.createStore(config, async (url, opts) => {
    commands = JSON.parse(opts.body);
    return { ok: true, json: async () => [{ result: 7 }] };
  });
  assert.equal(await okStore.incrBy('k', 3, 60), 7);
  assert.equal(commands[0][0], 'EVAL');
  assert.match(commands[0][1], /INCRBY/);
  assert.match(commands[0][1], /TTL/); // EXPIRE aman hanya bila tanpa TTL
  const errStore = core.createStore(config, async () => ({
    ok: true, json: async () => [{ error: 'WRONGTYPE' }],
  }));
  await assert.rejects(errStore.incrBy('k', 1, 60),
    (e) => e.status === 503 && e.code === 'store_unavailable');
  await assert.rejects(errStore.getStrict('k'), (e) => e.status === 503);
  // Cache tetap degradasi, bukan error.
  assert.deepEqual(await errStore.mget(['a']), [null]);
  // Map memori cap+evict tertua.
  const mem = core.createStore(core.readConfig(BASE_ENV),
    async () => { throw new Error('no'); }, { memoryCap: 3 });
  await mem.setMany([['a', '1'], ['b', '2'], ['c', '3'], ['d', '4']], 60);
  assert.equal(mem._memory.size, 3);
  assert.equal(await mem.get('a'), null);
  assert.equal(await mem.get('d'), '4');
});

test('M5: vercel.json API tanpa 308 trailingSlash, README checklist WAF', () => {
  const vj = JSON.parse(fs.readFileSync(
    path.join(__dirname, '../site/vercel.json'), 'utf8'));
  // Assert tepat: kunci trailingSlash tidak ada sama sekali.
  assert.ok(!('trailingSlash' in vj));
  const expected = Object.fromEntries(
    ['/download', '/privacy', '/reset-password', '/confirm-email',
      '/en', '/en/download', '/en/privacy', '/open'].map((d) => [d, d + '/']));
  assert.deepEqual(Object.fromEntries(
    (vj.redirects || []).map((r) => [r.source, r.destination])), expected);
  assert.ok((vj.redirects || []).every((r) => r.permanent === true));
  const readme = fs.readFileSync(
    path.join(__dirname, '../site/README.md'), 'utf8');
  assert.match(readme, /WAF/);
  assert.match(readme, /package-lock/);
  assert.match(readme, /noeviction/);
  assert.match(readme, /require\.resolve/);
});

test('LOW: provider per segmen jujur saat fallback sebagian (mixed)', async () => {
  const { svc } = makeService({}, {
    providers: {
      'google-translate-api-x': { configured: true,
        translate: async (texts) => [texts[0] + '!', undefined] },
      'deep-translator': { configured: true,
        translate: async (texts) => texts.map((t) => `DT:${t}`) },
    },
  });
  const res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  const p = JSON.parse(res.body);
  assert.equal(p.provider, 'mixed');
  assert.equal(p.segments[0].provider, 'google-translate-api-x');
  assert.equal(p.segments[1].provider, 'deep-translator');
});

test('LOW: cap output upstream + JSON raksasa ditolak per segmen', async () => {
  const big = 'x'.repeat(core.MAX_OUTPUT_SEGMENT_CHARS + 1);
  const { svc } = makeService({}, {
    providers: fakeProvider('google-translate-api-x',
      async () => [big, 'ok']),
  });
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  let p = JSON.parse(res.body);
  assert.equal(p.segments[0].status, 'untranslated');
  assert.equal(p.segments[1].status, 'translated');
  // JSON upstream > cap -> provider gagal -> untranslated, bukan OOM.
  const config = core.readConfig({ ...BASE_ENV,
    DEEP_TRANSLATOR_BASE_URL: 'https://deep.example.com',
    DEEP_TRANSLATOR_SHARED_TOKEN: 't' });
  const providers = core.createProviders(config, {
    fetchImpl: async () => ({ ok: true,
      text: async () => JSON.stringify({ texts: ['y'.repeat(600 * 1024)] }) }),
  });
  await assert.rejects(
    providers['deep-translator'].translate(['a'], 'en', 'id', 1000),
    /upstream_too_large/);
});

test('LOW: kunci kuota HMAC bukan sha256(sub/IP) polos', async () => {
  const keys = [];
  const inner = core.createStore(core.readConfig(BASE_ENV),
    async () => { throw new Error('no'); });
  const spy = { ...inner, mode: inner.mode,
    incrBy: async (k, by, ttl) => { keys.push(k); return inner.incrBy(k, by, ttl); } };
  const { svc } = makeService({}, { store: spy });
  const res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 200);
  const plainSub = crypto.createHash('sha256').update('user-1').digest('hex');
  const plainIp = crypto.createHash('sha256').update('203.0.113.9').digest('hex');
  assert.ok(keys.length >= 2);
  assert.ok(!keys.join(' ').includes(plainSub));
  assert.ok(!keys.join(' ').includes(plainIp));
  assert.ok(!keys.join(' ').includes('user-1'));
});

test('LOW: marker anti-tabrakan + TTL cache maks 30 hari + deadline auth', async () => {
  const text = '__HUTATSU_PH_0__ <i>Hello</i>';
  const { protectedText, tokens, suffix } = core.protectPlaceholders(text);
  assert.ok(!protectedText.includes('__HUTATSU_PH_0__ <i>'));
  assert.equal(core.restorePlaceholders(protectedText, tokens, suffix), text);
  assert.equal(core.readConfig({ ...BASE_ENV,
    TRANSLATE_CACHE_TTL_SECONDS: String(365 * 24 * 3600) }).cacheTtl,
    30 * 24 * 3600);
  const { svc } = makeService({ TRANSLATE_AUTH_TIMEOUT_MS: '100' }, {
    verifyJwt: () => new Promise(() => {}), // menggantung selamanya
  });
  const res = mockRes();
  const t0 = Date.now();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 503);
  assert.equal(JSON.parse(res.body).error.code, 'auth_unavailable');
  assert.ok(Date.now() - t0 < 3000);
});

/* ---------- regresi re-review V4 MEDIUM-1/2 + LOW ---------- */

function jwksFixture() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa',
    { modulusLength: 2048 });
  const jwk = { ...publicKey.export({ format: 'jwk' }), kid: 'k1' };
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const sign = (kid = 'k1') => {
    const head = b64({ alg: 'RS256', kid, typ: 'JWT' });
    const body = b64({ iss: 'https://example.supabase.co/auth/v1',
      aud: 'authenticated', sub: 'u', exp: now + 3600 });
    const sig = crypto.sign('RSA-SHA256',
      Buffer.from(`${head}.${body}`), privateKey).toString('base64url');
    return `${head}.${body}.${sig}`;
  };
  return { jwk, sign };
}

test('MEDIUM-1: fetch JWKS gagal -> 503, cooldown, kid tidak di-negative-cache', async () => {
  const { jwk, sign } = jwksFixture();
  let fetches = 0;
  let down = true;
  const verify = core.createJwksVerifier(core.readConfig(BASE_ENV),
    async () => {
      fetches += 1;
      if (down) throw new Error('jwks down');
      return { ok: true, json: async () => ({ keys: [jwk] }) };
    }, { failureCooldownMs: 60 });
  // Kid sah saat JWKS down: 503 jujur, bukan 401.
  await assert.rejects(verify(sign()),
    (e) => e.status === 503 && e.code === 'auth_unavailable');
  await assert.rejects(verify(sign('asing')),
    (e) => e.status === 503);
  assert.equal(fetches, 1); // cooldown kegagalan: tidak menghajar JWKS
  down = false;
  await new Promise((r) => setTimeout(r, 80)); // cooldown lewat
  // Kid yang sama tidak terblokir negative-cache: langsung lolos.
  assert.equal((await verify(sign())).sub, 'u');
  assert.ok(fetches >= 2);
});

test('MEDIUM-1: cache stale dipakai saat JWKS down, kid asing tetap 503', async () => {
  const { jwk, sign } = jwksFixture();
  let fetches = 0;
  let down = false;
  const verify = core.createJwksVerifier(core.readConfig(BASE_ENV),
    async () => {
      fetches += 1;
      if (down) return { ok: false, status: 503 };
      return { ok: true, json: async () => ({ keys: [jwk] }) };
    }, { cacheTtlMs: 10, failureCooldownMs: 10000 });
  assert.equal((await verify(sign())).sub, 'u'); // isi cache
  await new Promise((r) => setTimeout(r, 20)); // cache jadi stale
  down = true;
  assert.equal((await verify(sign())).sub, 'u'); // stale tetap melayani
  const afterStale = fetches;
  assert.equal((await verify(sign())).sub, 'u');
  assert.equal(fetches, afterStale); // cooldown: tanpa fetch berulang
  await assert.rejects(verify(sign('rotasi-baru')),
    (e) => e.status === 503 && e.code === 'auth_unavailable');
  assert.equal(fetches, afterStale);
});

test('MEDIUM-2: banjir cache tidak mengevict kuota/idempotency, cap byte', async () => {
  const store = core.createStore(core.readConfig(BASE_ENV),
    async () => { throw new Error('no'); },
    { memoryCap: 3, cacheByteCap: 400, strictMemoryCap: 10 });
  assert.equal(await store.reserve('idem:1',
    JSON.stringify({ state: 'pending', token: 't' }), 120), true);
  assert.equal(await store.incrBy('rl:chars:u', 10, 86400), 10);
  for (let i = 0; i < 50; i++) {
    await store.setMany([[`tr:v1:${i}`, 'x'.repeat(100)]], 60);
  }
  assert.ok(store._cacheMemory.size <= 3);
  assert.ok(store._memoryBytes() <= 400, `byte cache ${store._memoryBytes()}`);
  // Kuota + idempotency utuh sesudah banjir cache.
  assert.match(await store.getStrict('idem:1'), /pending/);
  assert.equal(await store.incrBy('rl:chars:u', 5, 86400), 15);
  assert.equal(await store.reserve('idem:1',
    JSON.stringify({ state: 'pending', token: 'lain' }), 120), false);
  // Pengembalian kuota hanya kunci yang ada, tidak membuat negatif.
  assert.equal(await store.incrBy('rl:chars:u', -15, 86400), 0);
  assert.equal(await store.incrBy('rl:chars:tidak-ada', -5, 86400), 0);
});

test('MEDIUM-2: Map ketat penuh fail-closed 503, entri hidup tidak di-evict', async () => {
  const store = core.createStore(core.readConfig(BASE_ENV),
    async () => { throw new Error('no'); }, { strictMemoryCap: 2 });
  assert.equal(await store.incrBy('a', 1, 60), 1);
  assert.equal(await store.incrBy('b', 1, 60), 1);
  await assert.rejects(store.incrBy('c', 1, 60), (e) => e.status === 503);
  await assert.rejects(store.reserve('idem:baru', '{}', 60),
    (e) => e.status === 503);
  assert.equal(await store.incrBy('a', 1, 60), 2); // entri lama utuh
  const byteStore = core.createStore(core.readConfig(BASE_ENV),
    async () => { throw new Error('no'); }, { strictByteCap: 200 });
  await assert.rejects(byteStore.reserve('idem:raksasa',
    'x'.repeat(500), 60), (e) => e.status === 503);
});

test('MEDIUM-2/LOW: health ok hanya provider dalam order + store produksi', async () => {
  const upstashEnv = {
    UPSTASH_REDIS_REST_URL: 'https://upstash.example.com',
    UPSTASH_REDIS_REST_TOKEN: 'token-uji',
  };
  // Siap produksi: Upstash + secret (cache HMAC) + provider dalam order.
  let { svc } = makeService(upstashEnv);
  let res = mockRes();
  core.handleHealth({ method: 'GET', headers: {} }, res, svc);
  let h = JSON.parse(res.body);
  assert.equal(res.statusCode, 200);
  assert.equal(h.ok, true);
  assert.equal(h.degraded, false);
  assert.equal(h.storeProductionReady, true);
  assert.equal(res.headers['cache-control'], 'no-store');
  // Provider terkonfigurasi tapi TIDAK dalam order -> tidak ok.
  ({ svc } = makeService({ ...upstashEnv,
    TRANSLATE_PROVIDER_ORDER: 'deep-translator' }));
  res = mockRes();
  core.handleHealth({ method: 'GET', headers: {} }, res, svc);
  h = JSON.parse(res.body);
  assert.equal(res.statusCode, 503);
  assert.equal(h.ok, false);
  assert.ok(h.degradedReasons.includes('no_provider_in_order'));
  assert.equal(h.providers[0].inOrder, false);
  // Breaker provider order terbuka semua -> 503 jujur.
  ({ svc } = makeService(upstashEnv));
  svc.breakers.recordFailure('google-translate-api-x', 429);
  res = mockRes();
  core.handleHealth({ method: 'GET', headers: {} }, res, svc);
  h = JSON.parse(res.body);
  assert.equal(res.statusCode, 503);
  assert.ok(h.degradedReasons.includes('provider_breaker_open'));
});

test('LOW: readJsonCapped streaming berhenti+cancel saat cap terlampaui', async () => {
  let yielded = 0;
  const body = {
    async *[Symbol.asyncIterator]() {
      for (let i = 0; i < 100; i++) {
        yielded += 1;
        yield Buffer.from('x'.repeat(1024));
      }
    },
  };
  await assert.rejects(core.readJsonCapped({ body }, 4096),
    /upstream_too_large/);
  assert.ok(yielded < 20, `streaming tidak berhenti dini: ${yielded}`);
  let cancelled = false;
  const readerBody = {
    getReader: () => ({
      read: async () => ({ done: false, value: Buffer.from('y'.repeat(8192)) }),
      cancel: async () => { cancelled = true; },
    }),
  };
  await assert.rejects(core.readJsonCapped({ body: readerBody }, 4096),
    /upstream_too_large/);
  assert.equal(cancelled, true);
  // Content-Length raksasa ditolak sebelum membaca body.
  let cancelled2 = false;
  await assert.rejects(core.readJsonCapped({
    headers: { get: () => '999999' },
    body: { cancel: async () => { cancelled2 = true; } },
  }, 4096), /upstream_too_large/);
  assert.equal(cancelled2, true);
  // JSON sah lewat streaming tetap ter-parse.
  const okBody = {
    async *[Symbol.asyncIterator]() {
      yield Buffer.from('{"a":');
      yield Buffer.from('1}');
    },
  };
  assert.deepEqual(await core.readJsonCapped({ body: okBody }, 4096), { a: 1 });
});

test('LOW: IPv6 publik lolos, TEST-NET v4/v6 + mapped privat ditolak', () => {
  const safe = (u) => core.isSafeOutboundUrl(u, false);
  assert.equal(safe('https://[2606:4700:4700::1111]/'), true);
  assert.equal(safe('https://[2001:4860:4860::8888]/'), true);
  assert.equal(safe('https://[2001:db8::1]/'), false); // TEST-NET IPv6
  assert.equal(safe('https://[fe80::1]/'), false);
  assert.equal(safe('https://[fd00::1]/'), false);
  assert.equal(safe('https://[::1]/'), false);
  assert.equal(safe('https://[::ffff:127.0.0.1]/'), false);
  assert.equal(safe('https://[::ffff:8.8.8.8]/'), true);
  assert.equal(safe('https://192.0.2.1/'), false); // TEST-NET-1
  assert.equal(safe('https://198.51.100.1/'), false); // TEST-NET-2
  assert.equal(safe('https://203.0.113.1/'), false); // TEST-NET-3
  assert.equal(safe('https://198.51.101.1/'), true); // tetangga publik
  assert.equal(safe('https://203.0.114.1/'), true);
  assert.equal(core.isPrivateHost('2606:4700:4700::1111'), false);
  assert.equal(core.isPrivateHost('2001:db8::1'), true);
});

test('LOW: kuota cache-hit tidak kena, gagal dikembalikan, 429 rollback', async () => {
  // Cache-hit gratis kuota karakter.
  let { svc } = makeService({ TRANSLATE_QUOTA_USER_CHARS_PER_DAY: '10' });
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc); // 10 char
  assert.equal(res.statusCode, 200);
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc); // cached
  assert.equal(res.statusCode, 200);
  assert.equal(JSON.parse(res.body).cached, true);
  res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody, segments: [{ id: 'n', text: 'Baru!' }],
  }), res, svc); // kerja baru melewati kuota penuh
  assert.equal(res.statusCode, 429);
  // Semua upstream gagal -> kuota dikembalikan, retry sah berhasil.
  let fail = true;
  ({ svc } = makeService({ TRANSLATE_QUOTA_USER_CHARS_PER_DAY: '10' }, {
    providers: fakeProvider('google-translate-api-x', async (texts) => {
      if (fail) throw Object.assign(new Error('upstream 503'), { status: 503 });
      return texts.map((t) => `ID:${t}`);
    }),
  }));
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(JSON.parse(res.body).segments[0].status, 'untranslated');
  fail = false;
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 200);
  assert.equal(JSON.parse(res.body).segments[0].status, 'translated');
  // Charge yang ditolak 429 tidak membakar kuota.
  ({ svc } = makeService({ TRANSLATE_QUOTA_USER_CHARS_PER_DAY: '10' }));
  res = mockRes();
  await core.handleTranslate(mockReq({
    ...validBody, segments: [{ id: 'n', text: 'x'.repeat(11) }],
  }), res, svc);
  assert.equal(res.statusCode, 429);
  res = mockRes();
  await core.handleTranslate(mockReq(validBody), res, svc);
  assert.equal(res.statusCode, 200);
});

test('LOW: limit pra-auth untuk auth-gagal + body invalid', async () => {
  let verifyCalls = 0;
  const { svc } = makeService(
    { TRANSLATE_RATE_LIMIT_PREAUTH_PER_MIN: '2' }, {
      verifyJwt: async () => {
        verifyCalls += 1;
        throw new core.ApiError(401, 'unauthorized', 'Token tidak valid.');
      },
    });
  for (const expected of [401, 401, 429]) {
    const res = mockRes();
    await core.handleTranslate(mockReq(validBody), res, svc);
    assert.equal(res.statusCode, expected);
  }
  assert.equal(verifyCalls, 2); // yang ketiga tidak menyentuh auth/JWKS
  const bad = makeService({ TRANSLATE_RATE_LIMIT_PREAUTH_PER_MIN: '2' });
  for (const expected of [400, 400, 429]) {
    const res = mockRes();
    await core.handleTranslate(mockReq({ ...validBody, target: 'xx' }),
      res, bad.svc);
    assert.equal(res.statusCode, expected);
  }
});

test('LOW: clientIp header Vercel, anti-spoof x-forwarded-for', () => {
  const req = (headers, remoteAddress = '10.0.0.1') =>
    ({ headers, socket: { remoteAddress } });
  assert.equal(core.clientIp(req({
    'x-real-ip': '198.51.101.7',
    'x-forwarded-for': '1.2.3.4, 198.51.101.7',
  })), '198.51.101.7');
  assert.equal(core.clientIp(req({
    'x-vercel-forwarded-for': '198.51.101.8',
    'x-forwarded-for': '1.2.3.4',
  })), '198.51.101.8');
  assert.equal(core.clientIp(req({ 'x-real-ip': 'bukan-ip' })),
    '10.0.0.1'); // header invalid -> socket
  assert.equal(core.clientIp(req({ 'x-real-ip': '2606:4700::1111' })),
    '2606:4700::1111');
  assert.equal(core.clientIp(req({}, '::ffff:198.51.101.9')),
    '198.51.101.9');
  assert.equal(core.clientIp({ headers: {}, socket: {} }), 'unknown');
});

test('LOW: content-type/body dicek (415/413/400, stream sah 200)', async () => {
  const { svc } = makeService();
  let res = mockRes();
  await core.handleTranslate(mockReq(validBody,
    { 'content-type': 'text/plain' }), res, svc);
  assert.equal(res.statusCode, 415);
  res = mockRes();
  await core.handleTranslate({
    method: 'POST', body: validBody,
    headers: { authorization: 'Bearer x' }, socket: {},
  }, res, svc);
  assert.equal(res.statusCode, 415); // tanpa content-type
  res = mockRes();
  await core.handleTranslate(mockReq(validBody,
    { 'content-length': String(300 * 1024) }), res, svc);
  assert.equal(res.statusCode, 413);
  res = mockRes();
  await core.handleTranslate(mockReq(
    { ...validBody, pad: 'x'.repeat(300 * 1024) }), res, svc);
  assert.equal(res.statusCode, 413); // objek ter-parse pun di-cap
  const streamReq = (text) => ({
    method: 'POST',
    headers: { authorization: 'Bearer x',
      'content-type': 'application/json; charset=utf-8' },
    socket: { remoteAddress: '198.51.101.9' },
    async *[Symbol.asyncIterator]() { yield Buffer.from(text); },
  });
  res = mockRes();
  await core.handleTranslate(streamReq('{bukan json'), res, svc);
  assert.equal(res.statusCode, 400);
  res = mockRes();
  await core.handleTranslate(streamReq(JSON.stringify({
    ...validBody, segments: [{ id: 's', text: 'Stream' }],
  })), res, svc);
  assert.equal(res.statusCode, 200);
  res = mockRes();
  await core.handleTranslate(mockReq(validBody,
    { 'idempotency-key': '   ' }), res, svc);
  assert.equal(res.statusCode, 400);
});

test('LOW: limit env invalid fallback+cap, auth config invalid ditolak', () => {
  const cfg = (env) => core.readConfig({ ...BASE_ENV, ...env });
  assert.equal(cfg({ TRANSLATE_RATE_LIMIT_USER_PER_MIN: '0' })
    .limits.userPerMin, 60);
  assert.equal(cfg({ TRANSLATE_RATE_LIMIT_USER_PER_MIN: '-5' })
    .limits.userPerMin, 60);
  assert.equal(cfg({ TRANSLATE_RATE_LIMIT_USER_PER_MIN: 'abc' })
    .limits.userPerMin, 60);
  assert.equal(cfg({ TRANSLATE_RATE_LIMIT_USER_PER_MIN: '999999' })
    .limits.userPerMin, 10000);
  assert.equal(cfg({}).limits.preAuthPerMin, 180);
  assert.equal(cfg({ SUPABASE_JWT_ISSUER:
    'https://example.supabase.co/auth/v1?x=1' }).authConfigured, false);
  assert.equal(cfg({ SUPABASE_JWT_AUDIENCE: '   ' }).authConfigured, false);
});
