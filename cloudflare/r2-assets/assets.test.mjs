import assert from 'node:assert/strict';
import { test } from 'node:test';
import worker, {
  FALLBACK_CACHE_CONTROL,
  RATE_LIMIT_DELTAS,
  RATE_LIMIT_PERIOD_SECONDS,
  cacheControlFor,
  chooseOutputFormat,
  configured,
  isVersioned,
  rateLimitDelta,
  rateLimitKey,
  validateKey,
} from './src/index.js';

// Pure node tests, no network: the R2 binding is a fake Map.
function fakeBucket(objects) {
  return {
    async get(key) {
      const o = objects[key];
      if (!o) return null;
      return { ...o, body: o.body ?? 'bytes' };
    },
    async head(key) {
      const o = objects[key];
      if (!o) return null;
      const { body, ...rest } = o;
      return rest;
    },
  };
}

const objects = {
  'og/landing-v2.png': {
    size: 1234,
    httpEtag: '"abc123"',
    httpMetadata: { contentType: 'image/png' },
  },
  'icons/ext-foo.webp': { size: 99, httpMetadata: { contentType: 'image/webp' } },
  'ext-index/index-v7.json': {
    size: 42,
    httpMetadata: { contentType: 'application/json; charset=utf-8' },
  },
  'release/release.json': { size: 10, httpMetadata: { contentType: 'application/json' } },
  'placeholder/cover.svg': { size: 5, httpMetadata: { contentType: 'image/svg+xml' } },
  'og/mislabelled.png': { size: 5, httpMetadata: { contentType: 'text/html' } },
};
// Fake rate limiter: records every counted request, answers a
// fixed verdict (or throws). Budget arithmetic itself is
// Cloudflare's; what is tested here is that every request class
// is counted, with the right key/weight, before any R2 work.
function fakeLimiter({ success = true, fail = false } = {}) {
  const calls = [];
  return {
    calls,
    async limit(opts) {
      calls.push(opts);
      if (fail) throw new Error('limiter down');
      return { success };
    },
  };
}
const env = {
  ASSETS: fakeBucket(objects),
  RATE_LIMITER: fakeLimiter(),
  BILLING_ALERT_CONFIRMED: 'true',
};
// Fake Images binding: records the transform, returns fixed bytes.
function fakeImages({ fail = false, status = 200 } = {}) {
  const calls = [];
  return {
    calls,
    input(stream) {
      const call = { stream };
      calls.push(call);
      return {
        transform(opts) { call.transform = opts; return this; },
        async output(opts) {
          call.output = opts;
          if (fail) throw new Error('9422 quota');
          return {
            response({ headers }) {
              return new Response('transformed', { status, headers });
            },
          };
        },
      };
    },
  };
}
const get = (path, e = env, init = {}) =>
  worker.fetch(new Request(`https://assets.example${path}`, init), e);

test('unconfigured (no bucket or no billing alert) degrades honestly', async () => {
  for (const e of [{}, { ASSETS: env.ASSETS }, { BILLING_ALERT_CONFIRMED: 'true' },
                   { ...env, BILLING_ALERT_CONFIRMED: 'yes' }]) {
    assert.equal(configured(e), false);
    const res = await get('/og/landing-v2.png', e);
    assert.equal(res.status, 503);
    assert.equal((await res.json()).configured, false);
    const h = await get('/health', e);
    assert.equal(h.status, 503);
    assert.equal((await h.json()).configured, false);
  }
  const h = await get('/health');
  assert.equal(h.status, 200);
  const body = await h.json();
  assert.equal(body.configured, true);
  assert.equal(body.images, 'fallback-original'); // no IMAGES binding in env
  assert.equal(body.rateLimit, 'binding');
});

test('no rate limiter binding: fail-closed 503, health says why', async () => {
  const e = { ASSETS: env.ASSETS, BILLING_ALERT_CONFIRMED: 'true' };
  assert.equal(configured(e), false);
  const res = await get('/ext-index/index-v7.json', e);
  assert.equal(res.status, 503);
  assert.equal((await res.json()).configured, false);
  const h = await get('/health', e);
  assert.equal(h.status, 503);
  assert.equal((await h.json()).rateLimit, 'unbound');
});

test('only GET/HEAD', async () => {
  for (const method of ['POST', 'PUT', 'DELETE', 'OPTIONS']) {
    const res = await get('/og/landing-v2.png', env, { method });
    assert.equal(res.status, 405);
    assert.equal(res.headers.get('Allow'), 'GET, HEAD');
  }
});

test('serves allowlisted assets with type, cache, etag; HEAD has no body', async () => {
  const res = await get('/og/landing-v2.png');
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Content-Type'), 'image/png');
  assert.equal(res.headers.get('Cache-Control'), 'public, max-age=31536000, immutable');
  assert.equal(res.headers.get('ETag'), '"abc123"');
  assert.equal(res.headers.get('X-Content-Type-Options'), 'nosniff');
  assert.equal(await res.text(), 'bytes');

  const head = await get('/og/landing-v2.png', env, { method: 'HEAD' });
  assert.equal(head.status, 200);
  assert.equal(head.headers.get('Content-Length'), '1234');
  assert.equal(await head.text(), '');

  const cond = await get('/og/landing-v2.png', env, {
    headers: { 'If-None-Match': '"abc123"' },
  });
  assert.equal(cond.status, 304);
  assert.equal(cond.headers.get('Content-Type'), 'image/png');
  assert.equal(cond.headers.get('X-Hutatsu-Transform'), 'original');
  assert.equal(cond.headers.get('ETag'), '"abc123"');

  const idx = await get('/ext-index/index-v7.json');
  assert.equal(idx.status, 200);
  assert.equal(idx.headers.get('Content-Type'), 'application/json');

  const rel = await get('/release/release.json');
  assert.equal(rel.headers.get('Cache-Control'), 'public, max-age=300, must-revalidate');

  const svg = await get('/placeholder/cover.svg');
  assert.equal(svg.headers.get('Content-Security-Policy'), "default-src 'none'; sandbox");
});

test('missing object and mislabelled upload', async () => {
  assert.equal((await get('/og/nope.png')).status, 404);
  assert.equal((await get('/og/mislabelled.png')).status, 502);
});

test('traversal / encoded / backslash / off-allowlist paths are refused', async () => {
  const bad = [
    '/../secret.png',
    '/og/../icons/x.png',
    '/og/%2e%2e/secret.png',
    '/og/%252e%252e/secret.png',
    '/og/x%2f..%2fsecret.png',
    '/og\\x.png',
    '/og/x%5c.png',
    '/og//x.png',
    '/og/.hidden.png',
    '/og/',
    '/private/x.png',
    '/avatar/user1.png',
    '/og/page.html',
    '/og/script.js',
    '/og/noext',
    '/ext-index/icon.png',
    '/og/data.json',
    '/OG/x.png',
  ];
  for (const path of bad) {
    assert.equal(validateKey(path), null, path);
    assert.equal((await get(path)).status, 404, path);
  }
  for (const path of ['/og/a.png', '/icons/a-b_c.webp', '/release/release.json',
                      '/placeholder/p.avif', '/ext-index/i.json']) {
    assert.ok(validateKey(path), path);
  }
});

test('variant rules: only w320/w640, only raster, no other query', async () => {
  assert.equal((await get('/og/landing-v2.png?v=w800')).status, 400);
  assert.equal((await get('/og/landing-v2.png?v=w320&x=1')).status, 400);
  assert.equal((await get('/og/landing-v2.png?x=1')).status, 400);
  assert.equal((await get('/release/release.json?v=w320')).status, 400);
  assert.equal((await get('/placeholder/cover.svg?v=w320')).status, 400);
});

test('no Images binding: variant falls back to original bytes', async () => {
  const res = await get('/icons/ext-foo.webp?v=w320');
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(await res.text(), 'bytes');
});

test('Images binding: fixed width, Accept-negotiated format', async () => {
  const images = fakeImages();
  const e = { ...env, IMAGES: images };
  const res = await get('/og/landing-v2.png?v=w640', e, {
    headers: { Accept: 'image/avif,image/webp,*/*' },
  });
  assert.equal(res.status, 200);
  assert.equal(await res.text(), 'transformed');
  assert.equal(res.headers.get('Content-Type'), 'image/avif');
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'w640');
  assert.equal(res.headers.get('ETag'), '"abc123-w640-avif"');
  assert.deepEqual(images.calls[0].transform, { width: 640 });
  assert.deepEqual(images.calls[0].output, { format: 'image/avif' });
  const h = await (await get('/health', e)).json();
  assert.equal(h.images, 'binding');
});

test('transform failure (quota 9422) falls back to original bytes', async () => {
  const e = { ...env, IMAGES: fakeImages({ fail: true }) };
  const res = await get('/icons/ext-foo.webp?v=w320', e);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(await res.text(), 'bytes');
});

test('HEAD variant never burns a transform', async () => {
  const images = fakeImages();
  const res = await get('/og/landing-v2.png?v=w320', { ...env, IMAGES: images },
    { method: 'HEAD', headers: { Accept: 'image/webp' } });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Content-Type'), 'image/webp');
  assert.equal(images.calls.length, 0);
});

test('output format negotiation is deterministic', () => {
  assert.equal(chooseOutputFormat('image/avif,*/*'), 'image/avif');
  assert.equal(chooseOutputFormat('image/webp'), 'image/webp');
  assert.equal(chooseOutputFormat('*/*'), 'image/jpeg');
  assert.equal(chooseOutputFormat(null), 'image/jpeg');
});

test('versioned detection drives immutable cache', () => {
  assert.equal(isVersioned('og/landing-v2.png'), true);
  assert.equal(isVersioned('ext-index/v7/index.json'), true);
  assert.equal(isVersioned('icons/foo-deadbeef12.png'), true);
  assert.equal(isVersioned('release/release-1.2.3.json'), true);
  assert.equal(isVersioned('og/landing.png'), false);
  assert.equal(isVersioned('release/release.json'), false);
  assert.match(cacheControlFor('og/landing.png', 'png'), /max-age=3600/);
  assert.match(cacheControlFor('ext-index/index.json', 'json'), /max-age=300/);
});

// --- Representation honesty (P2 regression): original, variant and
// fallback-original must never share ETag/cache identity. The asset
// below is versioned, so the pre-fix code answered fallbacks with
// the variant ETag + immutable year-long cache, pinning original
// bytes in caches as if they were the transformed variant.

test('fallback (no binding) on a versioned asset: fallback ETag, short cache, original type', async () => {
  const res = await get('/og/landing-v2.png?v=w320', env, {
    headers: { Accept: 'image/avif' },
  });
  assert.equal(res.status, 200);
  assert.equal(await res.text(), 'bytes');
  assert.equal(res.headers.get('Content-Type'), 'image/png');
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(res.headers.get('ETag'), '"abc123-fallback"');
  assert.equal(res.headers.get('Cache-Control'), FALLBACK_CACHE_CONTROL);
  assert.match(res.headers.get('Cache-Control'), /must-revalidate/);
  assert.doesNotMatch(res.headers.get('Cache-Control'), /immutable/);
});

test('fallback (transform throws / non-ok) on a versioned asset: same honest headers', async () => {
  for (const images of [fakeImages({ fail: true }), fakeImages({ status: 502 })]) {
    const res = await get('/og/landing-v2.png?v=w640', { ...env, IMAGES: images }, {
      headers: { Accept: 'image/webp' },
    });
    assert.equal(res.status, 200);
    assert.equal(await res.text(), 'bytes');
    assert.equal(res.headers.get('Content-Type'), 'image/png');
    assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
    assert.equal(res.headers.get('ETag'), '"abc123-fallback"');
    assert.equal(res.headers.get('Cache-Control'), FALLBACK_CACHE_CONTROL);
  }
});

test('HEAD variant without Images binding reports the fallback, not the variant', async () => {
  const res = await get('/og/landing-v2.png?v=w320', env, {
    method: 'HEAD',
    headers: { Accept: 'image/avif' },
  });
  assert.equal(res.status, 200);
  assert.equal(await res.text(), '');
  assert.equal(res.headers.get('Content-Type'), 'image/png');
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(res.headers.get('ETag'), '"abc123-fallback"');
  assert.equal(res.headers.get('Cache-Control'), FALLBACK_CACHE_CONTROL);
  assert.equal(res.headers.get('Content-Length'), '1234');
});

test('HEAD variant with Images binding reports the variant, still no transform burned', async () => {
  const images = fakeImages();
  const res = await get('/og/landing-v2.png?v=w320', { ...env, IMAGES: images }, {
    method: 'HEAD',
    headers: { Accept: 'image/webp' },
  });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Content-Type'), 'image/webp');
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'w320');
  assert.equal(res.headers.get('ETag'), '"abc123-w320-webp"');
  assert.equal(res.headers.get('Cache-Control'),
    'public, max-age=31536000, immutable');
  assert.equal(images.calls.length, 0);
});

test('304 for a variant describes the variant (type/transform/ETag/cache)', async () => {
  const images = fakeImages();
  const res = await get('/og/landing-v2.png?v=w320', { ...env, IMAGES: images }, {
    headers: { Accept: 'image/webp', 'If-None-Match': '"abc123-w320-webp"' },
  });
  assert.equal(res.status, 304);
  assert.equal(res.headers.get('Content-Type'), 'image/webp');
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'w320');
  assert.equal(res.headers.get('ETag'), '"abc123-w320-webp"');
  assert.equal(res.headers.get('Cache-Control'),
    'public, max-age=31536000, immutable');
  assert.equal(images.calls.length, 0); // 304 must not burn a transform
});

test('304 for a fallback describes the fallback', async () => {
  const res = await get('/og/landing-v2.png?v=w320', env, {
    headers: { Accept: 'image/avif', 'If-None-Match': '"abc123-fallback"' },
  });
  assert.equal(res.status, 304);
  assert.equal(res.headers.get('Content-Type'), 'image/png');
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(res.headers.get('ETag'), '"abc123-fallback"');
  assert.equal(res.headers.get('Cache-Control'), FALLBACK_CACHE_CONTROL);
});

test('a poisoned variant validator heals: fallback answers 200, not a lying 304', async () => {
  // Cache entry written by the pre-fix code: original bytes stored
  // under the variant ETag. Revalidating it against a fallback must
  // not 304 — the representations differ.
  const res = await get('/og/landing-v2.png?v=w320', env, {
    headers: { Accept: 'image/avif', 'If-None-Match': '"abc123-w320-avif"' },
  });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('ETag'), '"abc123-fallback"');
  assert.equal(res.headers.get('Cache-Control'), FALLBACK_CACHE_CONTROL);
});

test('fallback validator: 304 while still degraded, 200 variant once recovered', async () => {
  const degraded = await get(
    '/og/landing-v2.png?v=w320',
    { ...env, IMAGES: fakeImages({ fail: true }) },
    { headers: { Accept: 'image/webp', 'If-None-Match': '"abc123-fallback"' } },
  );
  assert.equal(degraded.status, 304);
  assert.equal(degraded.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(degraded.headers.get('Content-Type'), 'image/png');

  const recovered = await get(
    '/og/landing-v2.png?v=w320',
    { ...env, IMAGES: fakeImages() },
    { headers: { Accept: 'image/webp', 'If-None-Match': '"abc123-fallback"' } },
  );
  assert.equal(recovered.status, 200);
  assert.equal(await recovered.text(), 'transformed');
  assert.equal(recovered.headers.get('ETag'), '"abc123-w320-webp"');
  assert.equal(recovered.headers.get('X-Hutatsu-Transform'), 'w320');
});

test('Accept q=0 is honoured: refused formats are never served', async () => {
  assert.equal(chooseOutputFormat('image/avif;q=0,image/webp'), 'image/webp');
  assert.equal(chooseOutputFormat('image/avif;q=0.0, image/webp;q=0, */*'),
    'image/jpeg');
  assert.equal(chooseOutputFormat('image/webp;q=0'), 'image/jpeg');
  assert.equal(chooseOutputFormat('image/avif;q=0.8'), 'image/avif');

  const res = await get('/og/landing-v2.png?v=w320',
    { ...env, IMAGES: fakeImages() },
    { headers: { Accept: 'image/avif;q=0, image/webp' } });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Content-Type'), 'image/webp');
  assert.equal(res.headers.get('ETag'), '"abc123-w320-webp"');
});

test('storage failure is a 502, not a crash or a fake 404', async () => {
  const broken = {
    ...env,
    ASSETS: {
      async get() { throw new Error('boom'); },
      async head() { throw new Error('boom'); },
    },
  };
  assert.equal((await get('/og/landing-v2.png', broken)).status, 502);
});

test('over budget: 429 + Retry-After before any R2 work', async () => {
  let r2Hits = 0;
  const bucket = fakeBucket(objects);
  const counting = {
    async get(k) { r2Hits++; return bucket.get(k); },
    async head(k) { r2Hits++; return bucket.head(k); },
  };
  const e = {
    ASSETS: counting,
    RATE_LIMITER: fakeLimiter({ success: false }),
    BILLING_ALERT_CONFIRMED: 'true',
  };
  for (const path of ['/ext-index/index-v7.json', '/og/landing-v2.png',
                      '/health', '/nope.txt']) {
    const res = await get(path, e, {
      headers: { 'CF-Connecting-IP': '203.0.113.7' },
    });
    assert.equal(res.status, 429, path);
    assert.equal(
      res.headers.get('Retry-After'),
      String(RATE_LIMIT_PERIOD_SECONDS),
    );
    assert.equal(res.headers.get('Cache-Control'), 'no-store');
    assert.equal((await res.json()).error, 'rate_limited');
  }
  const post = await get('/og/landing-v2.png', e, { method: 'POST' });
  assert.equal(post.status, 429); // wrong-method floods counted too
  assert.equal(r2Hits, 0);
});

test('limiter failure is fail-closed 503, never a silent pass', async () => {
  const e = { ...env, RATE_LIMITER: fakeLimiter({ fail: true }) };
  const res = await get('/ext-index/index-v7.json', e);
  assert.equal(res.status, 503);
  assert.equal(
    res.headers.get('Retry-After'),
    String(RATE_LIMIT_PERIOD_SECONDS),
  );
  assert.equal((await res.json()).error, 'rate_limiter_unavailable');
  const nonsense = {
    ...env,
    RATE_LIMITER: { async limit() { return {}; } },
  };
  assert.equal((await get('/og/landing-v2.png', nonsense)).status, 503);
});

test('cost classes: index/variant/health/invalid drain faster', () => {
  const delta = (path, init = {}) => {
    const req = new Request('https://assets.example' + path, init);
    return rateLimitDelta(req, new URL(req.url));
  };
  assert.equal(delta('/icons/ext-foo.webp'), RATE_LIMIT_DELTAS.asset);
  assert.equal(delta('/og/landing-v2.png?v=w320'), RATE_LIMIT_DELTAS.variant);
  assert.equal(delta('/ext-index/index-v7.json'), RATE_LIMIT_DELTAS.index);
  assert.equal(delta('/release/release.json'), RATE_LIMIT_DELTAS.index);
  assert.equal(delta('/health'), RATE_LIMIT_DELTAS.health);
  assert.equal(delta('/private/secret.json'), RATE_LIMIT_DELTAS.invalid);
  assert.equal(delta('/private/x.png?v=w320'), RATE_LIMIT_DELTAS.invalid);
  assert.equal(delta('/og/landing-v2.png', { method: 'DELETE' }),
    RATE_LIMIT_DELTAS.invalid);
  assert.ok(RATE_LIMIT_DELTAS.index > RATE_LIMIT_DELTAS.variant);
  assert.ok(RATE_LIMIT_DELTAS.variant > RATE_LIMIT_DELTAS.asset);
});

test('budget key: CF-Connecting-IP only, forged headers share unknown', async () => {
  const limiter = fakeLimiter();
  const e = { ...env, RATE_LIMITER: limiter };
  const ip = { 'CF-Connecting-IP': '203.0.113.7' };
  await get('/og/landing-v2.png', e, { headers: ip });
  await get('/og/landing-v2.png', e, {
    headers: { ...ip, 'X-Forwarded-For': '198.51.100.1' },
  });
  await get('/og/landing-v2.png', e, {
    headers: { 'X-Forwarded-For': '198.51.100.2' },
  });
  await get('/og/landing-v2.png', e, {
    headers: { 'CF-Connecting-IP': 'not-an-ip!!' },
  });
  assert.deepEqual(limiter.calls.map((c) => c.key), [
    '203.0.113.7', '203.0.113.7', 'unknown', 'unknown',
  ]);
  const v6 = new Request('https://assets.example/', {
    headers: { 'CF-Connecting-IP': '2001:DB8::1' },
  });
  assert.equal(rateLimitKey(v6), '2001:db8::1');
});

test('GET/HEAD with a body is refused', async () => {
  for (const headers of [{ 'Content-Length': '5' },
                         { 'Transfer-Encoding': 'chunked' }]) {
    const res = await get('/ext-index/index-v7.json', env, { headers });
    assert.equal(res.status, 400);
    assert.equal((await res.json()).error, 'bad_body');
  }
  const ok = await get('/ext-index/index-v7.json', env, {
    headers: { 'Content-Length': '0' },
  });
  assert.equal(ok.status, 200);
// --- BE9 observability wiring ---
import { classifyRoute } from './src/index.js';

test('BE9 classifyRoute: index/release/asset/health/invalid, key only when allowlisted', () => {
  const at = (p) => classifyRoute(new URL(`https://assets.example${p}`));
  assert.deepEqual(at('/health'), { routeClass: 'health', key: null });
  assert.deepEqual(at('/ext-index/index-v7.json'),
    { routeClass: 'index', key: 'ext-index/index-v7.json' });
  assert.deepEqual(at('/release/release.json'),
    { routeClass: 'release', key: 'release/release.json' });
  assert.deepEqual(at('/og/landing-v2.png'),
    { routeClass: 'asset', key: 'og/landing-v2.png' });
  assert.deepEqual(at('/wp-admin/setup.php'), { routeClass: 'invalid', key: null });
  assert.deepEqual(at('/ext-index/../secret.json'), { routeClass: 'invalid', key: null });
});

test('BE9 health reports log mode without leaking secrets', async () => {
  const plain = await (await get('/health')).json();
  assert.equal(plain.logs, 'console-only');
  const wired = await (await get('/health', {
    ...env, AXIOM_DATASET: 'hutatsu-worker', AXIOM_TOKEN: 'tok-secret',
  })).json();
  assert.equal(wired.logs, 'axiom');
  assert.ok(!JSON.stringify(wired).includes('tok-secret'));
});

test('BE9 index fetch emits one structured event, no IP/query leak', async () => {
  const lines = [];
  const waited = [];
  const orig = console.log;
  console.log = (s) => lines.push(s);
  try {
    const res = await worker.fetch(
      new Request('https://assets.example/ext-index/index-v7.json?token=leak', {
        headers: { 'CF-Connecting-IP': '203.0.113.9' },
      }),
      env,
      { waitUntil: (p) => waited.push(p) },
    );
    assert.equal(res.status, 400); // bad_query: abuse signal, still logged
    await Promise.all(waited);
  } finally {
    console.log = orig;
  }
  assert.equal(lines.length, 1);
  const event = JSON.parse(lines[0]);
  assert.equal(event.worker, 'hutatsu-assets');
  assert.equal(event.routeClass, 'index');
  assert.equal(event.key, 'ext-index/index-v7.json');
  assert.equal(event.status, 400);
  assert.ok(!lines[0].includes('203.0.113.9'));
  assert.ok(!lines[0].includes('token=leak'));
});

// --- BE9 observability wiring ---
import { classifyRoute } from './src/index.js';

test('BE9 classifyRoute: index/release/asset/health/invalid, key only when allowlisted', () => {
  const at = (p) => classifyRoute(new URL(`https://assets.example${p}`));
  assert.deepEqual(at('/health'), { routeClass: 'health', key: null });
  assert.deepEqual(at('/ext-index/index-v7.json'),
    { routeClass: 'index', key: 'ext-index/index-v7.json' });
  assert.deepEqual(at('/release/release.json'),
    { routeClass: 'release', key: 'release/release.json' });
  assert.deepEqual(at('/og/landing-v2.png'),
    { routeClass: 'asset', key: 'og/landing-v2.png' });
  assert.deepEqual(at('/wp-admin/setup.php'), { routeClass: 'invalid', key: null });
  assert.deepEqual(at('/ext-index/../secret.json'), { routeClass: 'invalid', key: null });
});

test('BE9 health reports log mode without leaking secrets', async () => {
  const plain = await (await get('/health')).json();
  assert.equal(plain.logs, 'console-only');
  const wired = await (await get('/health', {
    ...env, AXIOM_DATASET: 'hutatsu-worker', AXIOM_TOKEN: 'tok-secret',
  })).json();
  assert.equal(wired.logs, 'axiom');
  assert.ok(!JSON.stringify(wired).includes('tok-secret'));
});

test('BE9 index fetch emits one structured event, no IP/query leak', async () => {
  const lines = [];
  const waited = [];
  const orig = console.log;
  console.log = (s) => lines.push(s);
  try {
    const res = await worker.fetch(
      new Request('https://assets.example/ext-index/index-v7.json?token=leak', {
        headers: { 'CF-Connecting-IP': '203.0.113.9' },
      }),
      env,
      { waitUntil: (p) => waited.push(p) },
    );
    assert.equal(res.status, 400); // bad_query: abuse signal, still logged
    await Promise.all(waited);
  } finally {
    console.log = orig;
  }
  assert.equal(lines.length, 1);
  const event = JSON.parse(lines[0]);
  assert.equal(event.worker, 'hutatsu-assets');
  assert.equal(event.routeClass, 'index');
  assert.equal(event.key, 'ext-index/index-v7.json');
  assert.equal(event.status, 400);
  assert.ok(!lines[0].includes('203.0.113.9'));
  assert.ok(!lines[0].includes('token=leak'));
});
